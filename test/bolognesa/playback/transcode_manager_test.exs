defmodule Bolognesa.Playback.TranscodeManagerTest do
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback, as: PlaybackContext
  use ExUnit.Case, async: false
  import Bolognesa.TranscodeFixtures
  import ExUnit.CaptureLog
  alias Bolognesa.Playback.Infrastructure.TranscodeManager
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.HlsPlaylist

  setup :transcode_source

  test "session lifecycle telemetry correlates offsets and precise stop causes", %{source: source} do
    attach_lifecycle()

    assert {:ok, session} =
             TranscodeManager.start(
               1,
               {:movie, 2},
               3,
               source,
               plan(source, :full_conversion),
               12_000
             )

    assert_receive {[:bolognesa, :playback, :session, :started], %{count: 1}, metadata}

    assert metadata == %{
             session_id: session.id,
             file_id: 3,
             strategy: :full_conversion,
             transport: :hls_js,
             offset_ms: 12_000
           }

    assert :ok = TranscodeManager.stop(session.id, :seek)
    assert_receive {[:bolognesa, :playback, :session, :closed], measurements, closed}
    assert measurements.count == 1
    assert measurements.duration_ms >= 0
    assert closed.reason == :seek
    assert closed.session_id == session.id
    refute Map.has_key?(closed, :path)
    refute Map.has_key?(closed, :actor_id)
  end

  test "reports preparation milestones and the final timeout snapshot", %{source: source} do
    attach_lifecycle()

    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :audio_conversion), 0)

    assert PlaybackContext.video_transcode_status(session.id) == :waiting
    File.write!(Path.join(session.directory, "seg-000000.ts"), "segment")

    File.write!(
      Path.join(session.directory, "index.m3u8"),
      "#EXTM3U\n#EXTINF:3.999,\nseg-000000.ts\n"
    )

    assert PlaybackContext.video_transcode_status(session.id) == :waiting

    assert_receive {[:bolognesa, :playback, :session, :preparation], first,
                    %{stage: :first_segment}}

    assert first.duration_ms >= 0
    assert first.published_ms == 3999
    assert first.segment_count == 1
    assert :ok = TranscodeManager.stop(session.id, :preparation_timeout)
    assert_receive {[:bolognesa, :playback, :session, :preparation], final, %{stage: :timeout}}
    assert final.published_ms == 3999
    assert final.segment_count == 1
    refute Map.has_key?(final, :first_progress_ms)
    refute Map.has_key?(final, :ffmpeg_output_ms)
  end

  test "FFmpeg progress is summarized at milestones without logging every report", %{
    source: source
  } do
    executable = Application.fetch_env!(:bolognesa, :ffmpeg_executable)

    File.write!(
      executable,
      "#!/bin/sh\nread line\nprintf 'frame=25\\nout_time_us=2500000\\nspeed=1.25x\\nprogress=continue\\n'\nread line\n"
    )

    attach_lifecycle()

    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :audio_conversion), 0)

    assert_receive {[:bolognesa, :playback, :session, :started], started, _}
    assert started.prelaunch_ms >= 0
    assert started.spawn_ms >= 0
    %{port: port} = :sys.get_state(server(session))
    Port.command(port, "start\n")

    assert_receive {[:bolognesa, :playback, :session, :preparation], first,
                    %{stage: :first_progress}},
                   5_000

    assert first.ffmpeg_frame == 25
    assert first.ffmpeg_output_ms == 2500
    assert first.ffmpeg_speed_milli == 1250
    assert first.first_progress_ms >= 0

    assert :ok = TranscodeManager.stop(session.id, :preparation_timeout)
    assert_receive {[:bolognesa, :playback, :session, :preparation], final, %{stage: :timeout}}
    assert final.ffmpeg_output_ms == 2500
    assert final.progress_age_ms >= 0
    assert final.first_progress_ms == first.first_progress_ms
    refute_receive {[:bolognesa, :playback, :session, :preparation], _, _}
  end

  test "starts with four published seconds, including after a seek", %{source: source} do
    attach_lifecycle()

    for offset <- [0, 12_000] do
      {:ok, session} =
        TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), offset)

      path = Path.join(session.directory, "index.m3u8")
      File.write!(path, "#EXTM3U\n#EXTINF:4.0,\nseg-000000.ts\n")
      assert PlaybackContext.video_transcode_status(session.id) == :waiting
      File.write!(Path.join(session.directory, "seg-000000.ts"), "segment")
      assert PlaybackContext.video_transcode_status(session.id) == :ready

      assert_receive {[:bolognesa, :playback, :session, :preparation], measurements,
                      %{stage: :ready}}

      assert measurements.segment_count == 1
      assert measurements.published_ms == 4000

      File.rm!(Path.join(session.directory, "seg-000000.ts"))
      assert PlaybackContext.video_transcode_status(session.id) == :waiting
    end
  end

  test "a long copied-video segment starts without waiting for the next GOP", %{source: source} do
    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :audio_conversion), 0)

    File.write!(Path.join(session.directory, "seg-000000.ts"), "segment")
    path = Path.join(session.directory, "index.m3u8")
    File.write!(path, "#EXTM3U\n#EXTINF:10.427,\nseg-000000.ts\n")
    assert PlaybackContext.video_transcode_status(session.id) == :ready
  end

  test "fMP4 fragments count as published segments", %{source: source} do
    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :audio_conversion), 0)

    path = Path.join(session.directory, "index.m3u8")
    File.write!(path, "#EXTM3U\n#EXT-X-MAP:URI=\"init.mp4\"\n#EXTINF:4.0,\nseg-000003.m4s\n")
    assert PlaybackContext.video_transcode_status(session.id) == :waiting
    File.write!(Path.join(session.directory, "seg-000003.m4s"), "fragment")
    assert PlaybackContext.video_transcode_status(session.id) == :ready
    assert HlsPlaylist.last_segment(session.directory) == 3
  end

  test "short segments accumulate four seconds and every referenced file must exist", %{
    source: source
  } do
    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :audio_conversion), 0)

    path = Path.join(session.directory, "index.m3u8")
    File.write!(Path.join(session.directory, "seg-000000.ts"), "segment")
    File.write!(path, "#EXTM3U\n#EXTINF:2.0,\nseg-000000.ts\n")
    assert PlaybackContext.video_transcode_status(session.id) == :waiting
    File.write!(path, "#EXTM3U\n#EXTINF:2.0,\nseg-000000.ts\n#EXTINF:2.0,\nseg-000001.ts\n")
    assert PlaybackContext.video_transcode_status(session.id) == :waiting
    File.write!(Path.join(session.directory, "seg-000001.ts"), "segment")
    assert PlaybackContext.video_transcode_status(session.id) == :ready
  end

  test "a short completed playlist can start without three segments", %{source: source} do
    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 59_000)

    path = Path.join(session.directory, "index.m3u8")
    File.write!(path, "#EXTM3U\n#EXT-X-ENDLIST\n")
    assert PlaybackContext.video_transcode_status(session.id) == :waiting
    File.write!(Path.join(session.directory, "seg-000000.ts"), "segment")
    File.write!(path, "#EXTM3U\n#EXTINF:1.0,\nseg-000000.ts\n#EXT-X-ENDLIST\n")
    assert PlaybackContext.video_transcode_status(session.id) == :ready
  end

  test "allows one running conversion and releases it on stop", %{source: source} do
    assert {:ok, session} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    assert {:error, :busy} =
             TranscodeManager.start(2, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    assert {:ok, ^session} = TranscodeManager.lookup(session.id)
    assert :ok = TranscodeManager.stop(session.id)
    assert {:error, :not_found} = TranscodeManager.lookup(session.id)

    assert {:ok, _} =
             TranscodeManager.start(
               1,
               {:movie, 2},
               3,
               source,
               plan(source, :full_conversion),
               1_000
             )
  end

  test "a new playback replaces the same actor's session", %{source: source} do
    assert {:ok, previous} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    assert {:ok, next} =
             TranscodeManager.start(1, {:movie, 4}, 5, source, plan(source, :full_conversion), 0)

    assert next.id != previous.id
    assert {:error, :not_found} = TranscodeManager.lookup(previous.id)
    refute File.exists?(previous.directory)
    assert {:ok, ^next} = TranscodeManager.lookup(next.id)
    assert :ok = TranscodeManager.stop(previous.id)
    assert {:ok, ^next} = TranscodeManager.lookup(next.id)
  end

  test "unavailable replacement source keeps the current session", %{source: source} do
    {:ok, previous} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    fragment = Path.join(previous.directory, "seg-000000.ts")
    File.write!(fragment, "published fragment")

    missing = %{source | relative_path: "missing.avi"}

    assert {:error, :unreadable} =
             TranscodeManager.start(1, {:movie, 4}, 5, missing, plan(source, :full_conversion), 0)

    assert {:ok, ^previous} = TranscodeManager.lookup(previous.id)
    assert File.read!(fragment) == "published fragment"
  end

  test "missing FFmpeg keeps the current session", %{source: source} do
    {:ok, previous} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    Application.put_env(:bolognesa, :ffmpeg_executable, Path.join(source.path, "missing-ffmpeg"))

    assert {:error, :tool_unavailable} =
             TranscodeManager.start(1, {:movie, 4}, 5, source, plan(source, :full_conversion), 0)

    assert {:ok, ^previous} = TranscodeManager.lookup(previous.id)
    assert File.dir?(previous.directory)
  end

  test "closing the owning page releases the conversion", %{source: source} do
    attach_lifecycle()
    caller = self()

    owner =
      spawn(fn ->
        send(
          caller,
          {:started,
           TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)}
        )

        receive do
          :close -> :ok
        end
      end)

    assert_receive {:started, {:ok, session}}, 5_000
    %{port: port} = :sys.get_state(server(session))
    ref = :erlang.monitor(:port, port)
    send(owner, :close)
    assert_receive {:DOWN, ^ref, :port, ^port, _}, 5_000

    assert_receive {[:bolognesa, :playback, :session, :closed], _,
                    %{
                      reason: :owner_terminated,
                      termination_reason: :normal
                    }}

    assert {:error, :not_found} = TranscodeManager.lookup(session.id)
    refute File.exists?(session.directory)
  end

  test "production pauses ahead of the browser's requests and continues as it catches up", %{
    source: source
  } do
    attach_lifecycle()

    assert {:ok, session} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    publish(session, 0..6)
    assert :ok = TranscodeManager.touch(session.id, 0)
    refute suspended?(session)

    # Eight segments ahead of the last request is the bound.
    publish(session, 0..8)
    send(server(session), :tick)
    assert suspended?(session)

    assert_receive {[:bolognesa, :playback, :session, :paced], %{count: 1} = suspend,
                    %{action: :suspend, session_id: id}}

    assert id == session.id
    refute Map.has_key?(suspend, :duration_ms)

    # Requests while paused keep it suspended until the lead drops to five segments.
    assert :ok = TranscodeManager.touch(session.id, 2)
    assert suspended?(session)
    assert :ok = TranscodeManager.touch(session.id, 3)
    refute suspended?(session)

    assert_receive {[:bolognesa, :playback, :session, :paced], %{count: 1, duration_ms: ms},
                    %{action: :resume}}

    assert ms >= 0

    # A request without a segment (resume) only renews activity.
    assert :ok = TranscodeManager.touch(session.id)
    assert :ok = TranscodeManager.stop(session.id)
    assert {:error, :not_found} = TranscodeManager.touch(session.id, 4)
  end

  test "an older segment request never lowers the bound", %{source: source} do
    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    publish(session, 0..9)
    assert :ok = TranscodeManager.touch(session.id, 4)
    assert :ok = TranscodeManager.touch(session.id, 0)
    refute suspended?(session)
  end

  defp publish(session, numbers) do
    entries =
      Enum.map_join(numbers, fn n ->
        "#EXTINF:4.0,\nseg-#{String.pad_leading("#{n}", 6, "0")}.ts\n"
      end)

    File.write!(Path.join(session.directory, "index.m3u8"), "#EXTM3U\n" <> entries)
  end

  defp suspended?(session), do: :sys.get_state(server(session)).suspended?

  defp server(session) do
    [{pid, _}] = Registry.lookup(TranscodeManager.Registry, {:id, session.id})
    pid
  end

  test "supervised shutdown stops a suspended FFmpeg", %{source: source} do
    restart_manager([])

    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    {:os_pid, os_pid} = Port.info(:sys.get_state(server(session)).port, :os_pid)
    publish(session, 0..8)
    send(server(session), :tick)
    assert suspended?(session)

    :ok = stop_supervised(TranscodeManager)

    refute File.exists?(session.directory)
    refute os_process_alive?(os_pid)
  end

  # The application's manager uses the configured limit; tests run their own tree instead.
  defp restart_manager(opts) do
    :ok = Supervisor.terminate_child(Bolognesa.Supervisor, TranscodeManager)
    on_exit(fn -> Supervisor.restart_child(Bolognesa.Supervisor, TranscodeManager) end)
    start_supervised!({TranscodeManager, opts})
  end

  defp session_directories do
    Application.fetch_env!(:bolognesa, :transcode_root)
    |> File.ls!()
    |> Enum.filter(&String.starts_with?(&1, "session-"))
  end

  test "different actors convert in parallel up to the configured limit", %{source: source} do
    restart_manager(max_sessions: 2)
    conversion = plan(source, :full_conversion)

    assert {:ok, first} = TranscodeManager.start(1, {:movie, 2}, 3, source, conversion, 0)
    assert {:ok, second} = TranscodeManager.start(2, {:movie, 2}, 3, source, conversion, 0)
    assert {:error, :busy} = TranscodeManager.start(3, {:movie, 2}, 3, source, conversion, 0)
    assert length(session_directories()) == 2

    # Replacing an actor's own session succeeds while the limit is full.
    assert {:ok, next} = TranscodeManager.start(1, {:movie, 4}, 5, source, conversion, 0)
    assert {:error, :not_found} = TranscodeManager.lookup(first.id)
    refute File.exists?(first.directory)
    assert {:ok, ^second} = TranscodeManager.lookup(second.id)
    assert {:ok, ^next} = TranscodeManager.lookup(next.id)
    assert length(session_directories()) == 2

    assert :ok = TranscodeManager.stop_by_actor(2)
    assert {:ok, _} = TranscodeManager.start(3, {:movie, 2}, 3, source, conversion, 0)
  end

  test "a replacement keeps the actor's slot while another actor starts at the same time", %{
    source: source
  } do
    restart_manager(max_sessions: 1)
    conversion = plan(source, :full_conversion)

    for _attempt <- 1..20 do
      holder = owned_start([1, {:movie, 2}, 3, source, conversion, 0])
      send(holder, :go)
      assert_receive {:started, ^holder, {:ok, _}}

      replacing = owned_start([1, {:movie, 2}, 3, source, conversion, 1_000, :seek])
      other = owned_start([2, {:movie, 2}, 3, source, conversion, 0])
      send(other, :go)
      send(replacing, :go)

      assert_receive {:started, ^replacing, {:ok, _}}, 5_000
      assert_receive {:started, ^other, {:error, :busy}}, 5_000

      TranscodeManager.stop_all()
      Enum.each([holder, replacing, other], &send(&1, :close))
    end
  end

  # The starting process owns the session, so it stays alive until told to close.
  defp owned_start(args) do
    test = self()

    spawn_link(fn ->
      receive do
        :go -> send(test, {:started, self(), apply(TranscodeManager, :start, args)})
      end

      receive do
        :close -> :ok
      end
    end)
  end

  test "a crashing session is cleaned up without affecting another one", %{source: source} do
    restart_manager(max_sessions: 2)
    conversion = plan(source, :full_conversion)
    {:ok, crashing} = TranscodeManager.start(1, {:movie, 2}, 3, source, conversion, 0)
    {:ok, other} = TranscodeManager.start(2, {:movie, 2}, 3, source, conversion, 0)
    pid = server(crashing)
    ref = Process.monitor(pid)

    capture_log(fn ->
      catch_exit(GenServer.call(pid, :unexpected))
      assert_receive {:DOWN, ^ref, :process, ^pid, _}
    end)

    assert {:error, :not_found} = TranscodeManager.lookup(crashing.id)
    refute File.exists?(crashing.directory)
    assert {:ok, ^other} = TranscodeManager.lookup(other.id)
    assert {:ok, _} = TranscodeManager.start(3, {:movie, 2}, 3, source, conversion, 0)
  end

  test "an FFmpeg that ignores termination is killed and its directory removed", %{
    source: source
  } do
    attach_lifecycle()
    stubborn = Path.join(source.path, "stubborn-ffmpeg")

    # The progress line shows the process is running with TERM already ignored.
    File.write!(
      stubborn,
      "#!/bin/sh\ntrap '' TERM\nprintf 'frame=1\\nprogress=continue\\n'\nwhile :; do sleep 1; done\n"
    )

    File.chmod!(stubborn, 0o700)
    Application.put_env(:bolognesa, :ffmpeg_executable, stubborn)

    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    {:os_pid, os_pid} = Port.info(:sys.get_state(server(session)).port, :os_pid)

    preparation = [:bolognesa, :playback, :session, :preparation]
    assert_receive {^preparation, _, %{stage: :first_progress}}, 5_000

    assert :ok = TranscodeManager.stop(session.id)
    refute File.exists?(session.directory)
    refute os_process_alive?(os_pid)
  end

  defp os_process_alive?(os_pid) do
    {_, status} = System.cmd("kill", ["-0", Integer.to_string(os_pid)], stderr_to_stdout: true)
    status == 0
  end

  test "the periodic check closes a session over the temporary-storage limit", %{source: source} do
    assert {:ok, session} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    # A sparse file reports a large size without using disk space.
    {:ok, file} = :file.open(Path.join(session.directory, "seg-000000.ts"), [:write, :raw])
    {:ok, _} = :file.position(file, 513 * 1_024 * 1_024)
    :ok = :file.truncate(file)
    :ok = :file.close(file)

    pid = server(session)
    ref = Process.monitor(pid)
    send(pid, :tick)
    assert_receive {:DOWN, ^ref, :process, ^pid, _}

    assert {:error, :not_found} = TranscodeManager.lookup(session.id)
    refute File.exists?(session.directory)
  end

  test "a cleanly finished FFmpeg keeps its published session", %{source: source} do
    done = Path.join(source.path, "done-ffmpeg")
    File.write!(done, "#!/bin/sh\nread line\nexit 0\n")
    File.chmod!(done, 0o700)
    good = Application.fetch_env!(:bolognesa, :ffmpeg_executable)
    Application.put_env(:bolognesa, :ffmpeg_executable, done)
    on_exit(fn -> Application.put_env(:bolognesa, :ffmpeg_executable, good) end)

    assert {:ok, session} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    pid = server(session)
    %{port: port} = :sys.get_state(pid)
    ref = :erlang.monitor(:port, port)
    Port.command(port, "\n")
    assert_receive {:DOWN, ^ref, :port, ^port, _}, 5_000
    _ = :sys.get_state(pid)

    assert {:ok, %{status: :finished}} = TranscodeManager.lookup(session.id)
    assert File.dir?(session.directory)
    publish(session, 0..8)
    assert :ok = TranscodeManager.touch(session.id, 0)
    refute suspended?(session)
  end

  test "only the owning actor can resume a session", %{source: source} do
    assert {:ok, session} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    owner = %AuthenticatedUser{id: 1, role: :admin}
    other = %AuthenticatedUser{id: 2, role: :admin}

    assert :ok = PlaybackContext.resume_video_transcode(owner, session.id)
    assert {:error, :not_found} = PlaybackContext.resume_video_transcode(other, session.id)
    assert {:error, :not_found} = PlaybackContext.resume_video_transcode(owner, "unknown")
  end

  test "logout cleanup only stops the matching actor", %{source: source} do
    assert {:ok, session} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    assert :ok = TranscodeManager.stop_by_actor(2)
    assert {:ok, _} = TranscodeManager.lookup(session.id)
    assert :ok = TranscodeManager.stop_by_actor(1)
    assert {:error, :not_found} = TranscodeManager.lookup(session.id)
  end

  test "rejects a temporary directory inside a media library", %{source: source} do
    Application.put_env(:bolognesa, :transcode_root, Path.join(source.path, "hls"))

    assert {:error, :unsafe_root} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)
  end

  test "a failed FFmpeg releases the only conversion slot", %{source: source} do
    bad = Path.join(source.path, "bad-ffmpeg")
    File.write!(bad, "#!/bin/sh\nread line\nexit 2\n")
    File.chmod!(bad, 0o700)
    good = Application.fetch_env!(:bolognesa, :ffmpeg_executable)
    Application.put_env(:bolognesa, :ffmpeg_executable, bad)

    assert {:ok, session} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)

    pid = server(session)
    ref = Process.monitor(pid)
    Port.command(:sys.get_state(pid).port, "\n")
    assert_receive {:DOWN, ^ref, :process, ^pid, _}, 5_000
    assert {:error, :not_found} = TranscodeManager.lookup(session.id)
    Application.put_env(:bolognesa, :ffmpeg_executable, good)

    assert {:ok, _} =
             TranscodeManager.start(1, {:movie, 2}, 3, source, plan(source, :full_conversion), 0)
  end

  test "negotiated sessions retain the selected actions across a seek", %{source: original} do
    {source, plan} = negotiated_source(original)
    attach_lifecycle()
    assert {:ok, first} = TranscodeManager.start(1, {:movie, 2}, 3, source, plan, 0)

    assert_receive {[:bolognesa, :playback, :session, :started], _,
                    %{strategy: :remux, transport: :hls_js}}

    assert first.plan == plan
    assert first.plan.mode == :remux
    assert {:error, :busy} = TranscodeManager.start(2, {:movie, 2}, 3, source, plan, 0)
    assert {:ok, next} = TranscodeManager.start(1, {:movie, 2}, 3, source, plan, 10_000, :seek)
    assert next.plan == plan
    assert next.offset_ms == 10_000
    refute next.id == first.id
    refute File.exists?(first.directory)
  end
end
