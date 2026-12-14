defmodule BolognesaWeb.LiveSupport.PlaybackAttemptTest do
  use ExUnit.Case, async: true
  alias BolognesaWeb.LiveSupport.PlaybackAttempt

  @now 1_000_000
  @candidate %{
    id: "c0",
    transports: [:file],
    plan: %{configuration: %{mime: "video/mp4", video: "h264", audio: "aac"}}
  }

  defp checking(file_id \\ 3) do
    {attempt, [effect]} = PlaybackAttempt.select(PlaybackAttempt.new(), file_id)

    source = %{duration_ms: 60_000, tracks: [], subtitles: []}
    {attempt, _} = PlaybackAttempt.resolve(attempt, effect, {:ok, source, [@candidate]}, @now)

    attempt
  end

  describe "selecting a version" do
    test "stops the displayed session and asks for the file's candidates" do
      displayed = %{PlaybackAttempt.new() | session: %{id: "old"}, file_id: 2}

      assert {attempt, effects} = PlaybackAttempt.select(displayed, 3)

      assert effects == [{:stop_session, "old", :version_selected}, {:load_candidates, 3, nil}]
      assert attempt.file_id == 3
      assert attempt.session == nil
      assert is_binary(attempt.id)
      refute attempt.recovery_used?
    end

    test "loaded candidates start a capability probe with a timeout" do
      {attempt, [effect]} = PlaybackAttempt.select(PlaybackAttempt.new(), 3)

      assert {checking, [{:schedule_capability_timeout, generation, 5_000}]} =
               PlaybackAttempt.resolve(
                 attempt,
                 effect,
                 {:ok, %{duration_ms: 60_000, tracks: [], subtitles: []}, [@candidate]},
                 @now
               )

      assert checking.phase == :checking
      assert checking.duration_ms == 60_000

      assert checking.probe == %{
               generation: generation,
               candidates: [
                 %{
                   id: "c0",
                   transports: [:file],
                   configuration: %{mime: "video/mp4", video: "h264", audio: "aac"}
                 }
               ]
             }
    end

    test "a candidate error fails the attempt with its reason" do
      {attempt, [effect]} = PlaybackAttempt.select(PlaybackAttempt.new(), 3)

      assert {failed, []} = PlaybackAttempt.resolve(attempt, effect, {:error, :missing}, @now)
      assert failed.phase == :error
      assert failed.error == {:preparation, :missing}
    end

    test "the capability timeout fails only the probe it was scheduled for" do
      attempt = checking()

      assert PlaybackAttempt.capability_timed_out(attempt, "stale") == {attempt, []}

      assert {failed, []} =
               PlaybackAttempt.capability_timed_out(attempt, attempt.probe.generation)

      assert failed.error == {:preparation, :detection_unknown}
      assert failed.probe == nil
    end
  end

  @plan %{mode: :remux, transport: :hls}
  @session %{id: "s1", file_id: 3, duration_ms: 60_000, offset_ms: 0, plan: @plan}

  defp delivery(attempt, offset \\ 0, reason \\ :version_selected, autoplay \\ :keep),
    do: {:deliver, attempt.file_id, attempt.plan, offset, reason, autoplay}

  defp preparing do
    attempt = %{checking() | plan: @plan, probe: nil}

    {attempt, _} =
      PlaybackAttempt.resolve(attempt, delivery(attempt), {:ok, :transcode, @session}, @now)

    attempt
  end

  defp streaming do
    {attempt, _} =
      PlaybackAttempt.resolve(preparing(), {:fetch_status, "s1"}, :ready, @now)

    attempt
  end

  describe "delivery" do
    test "direct delivery is ready immediately and a conversion prepares with a poll" do
      attempt = %{checking() | plan: @plan, probe: nil}

      assert {%{phase: :ready, session: nil, file_id: 3}, []} =
               PlaybackAttempt.resolve(attempt, delivery(attempt), {:ok, :direct}, @now)

      assert {prepared, [{:schedule_poll, "s1", 250}]} =
               PlaybackAttempt.resolve(
                 attempt,
                 delivery(attempt),
                 {:ok, :transcode, @session},
                 @now
               )

      assert prepared.phase == :preparing
      assert prepared.session == @session
      assert prepared.stream_autoplay?
      assert prepared.deadline == @now + 60_000

      assert {%{error: {:preparation, :busy}}, []} =
               PlaybackAttempt.resolve(attempt, delivery(attempt), {:error, :busy}, @now)
    end

    test "a seek on the displayed stream redelivers at the offset and keeps the play state" do
      attempt = streaming()

      assert PlaybackAttempt.seek(attempt, %{"session_id" => "old", "position_ms" => "10"}) ==
               {attempt, []}

      assert PlaybackAttempt.seek(attempt, %{"session_id" => "s1", "position_ms" => "60001"}) ==
               {attempt, []}

      assert {^attempt, [effect]} =
               PlaybackAttempt.seek(attempt, %{
                 "session_id" => "s1",
                 "position_ms" => "30000",
                 "playing" => false
               })

      assert effect == delivery(attempt, 30_000, :seek, false)

      for playing <- [true, "true"] do
        params = %{"session_id" => "s1", "position_ms" => "30000", "playing" => playing}

        assert {_, [{:deliver, 3, _, 30_000, :seek, autoplay}]} =
                 PlaybackAttempt.seek(attempt, params)

        assert autoplay == (playing == true)
      end

      next = %{@session | id: "s2", offset_ms: 30_000}

      assert {%{session: ^next, stream_autoplay?: false}, _} =
               PlaybackAttempt.resolve(attempt, effect, {:ok, :transcode, next}, @now)
    end
  end

  describe "preparation polling" do
    test "a due poll checks only the session still preparing" do
      attempt = preparing()

      assert PlaybackAttempt.poll_due(attempt, "old") == {attempt, []}
      assert PlaybackAttempt.poll_due(attempt, "s1") == {attempt, [{:fetch_status, "s1"}]}

      failed = %{attempt | phase: :error, error: {:transcode, :interrupted}}
      assert PlaybackAttempt.poll_due(failed, "s1") == {failed, []}
    end

    test "a ready stream starts paused" do
      assert %{phase: :ready, stream_ready?: true, stream_paused?: true} = streaming()
    end

    test "waiting polls again until the sixty second deadline, then stops the session" do
      attempt = preparing()

      assert {%{phase: :preparing}, [{:schedule_poll, "s1", 500}]} =
               PlaybackAttempt.resolve(attempt, {:fetch_status, "s1"}, :waiting, @now + 45_000)

      assert {failed, [{:stop_session, "s1", :preparation_timeout}]} =
               PlaybackAttempt.resolve(attempt, {:fetch_status, "s1"}, :waiting, @now + 60_000)

      assert failed.error == {:transcode, :preparation}

      assert {%{error: {:transcode, :preparation}}, []} =
               PlaybackAttempt.resolve(attempt, {:fetch_status, "s1"}, {:error, :failed}, @now)
    end
  end

  defp failure(attempt, kind, position \\ "1000"),
    do: %{"attempt_id" => attempt.id, "error_kind" => kind, "position_ms" => position}

  defp with_report(attempt),
    do: %{attempt | report: %{"generation" => "g"}, candidates: [@candidate]}

  describe "client failures" do
    test "only failures of the current ready attempt within the media duration count" do
      attempt = with_report(streaming())
      params = Map.put(failure(attempt, "network"), "session_id", "s1")

      for stale <- [
            %{params | "attempt_id" => "previous"},
            %{params | "session_id" => "previous"},
            %{params | "position_ms" => "60001"}
          ] do
        assert PlaybackAttempt.client_failed(attempt, :session, stale) == {attempt, []}
      end

      direct = %{attempt | session: nil}
      file_params = Map.put(failure(direct, "network"), "file_id", "3")
      assert PlaybackAttempt.client_failed(attempt, :file, file_params) == {attempt, []}

      assert PlaybackAttempt.client_failed(direct, :file, %{file_params | "file_id" => "4"}) ==
               {direct, []}

      assert {%{error: {:transcode, :interrupted}}, []} =
               PlaybackAttempt.client_failed(direct, :file, file_params)
    end

    test "network, aborted and unknown failures stop the stream as interrupted" do
      attempt = with_report(streaming())

      for kind <- ["network", "aborted", "unknown"] do
        params = Map.put(failure(attempt, kind), "session_id", "s1")

        assert {%{error: {:transcode, :interrupted}}, [{:stop_session, "s1", :client_error}]} =
                 PlaybackAttempt.client_failed(attempt, :session, params)
      end

      params = Map.put(failure(attempt, "decode"), "session_id", "s1")
      assert PlaybackAttempt.client_failed(attempt, :session, params) == {attempt, []}
    end

    test "a media failure recovers once to a different compatible conversion" do
      attempt = with_report(streaming())
      params = Map.put(failure(attempt, "media", "2000"), "session_id", "s1")

      assert {recovering, [select]} = PlaybackAttempt.client_failed(attempt, :session, params)
      assert recovering.recovery_used?
      refute recovering.compatible_available?

      assert select ==
               {:select_plan, {:recovery, 2000}, 3, [@candidate],
                %{"generation" => "g", "preference" => "compatible"}}

      full = %{mode: :full_conversion, transport: :hls}

      assert {%{plan: ^full}, effects} =
               PlaybackAttempt.resolve(recovering, select, {:ok, full}, @now)

      assert effects == [
               {:stop_session, "s1", :client_error},
               {:deliver, 3, full, 2000, :session_replaced, :keep}
             ]

      assert {%{error: {:preparation, :unsupported}}, [{:stop_session, "s1", :client_error}]} =
               PlaybackAttempt.resolve(recovering, select, {:ok, @plan}, @now)

      assert {%{error: {:preparation, :busy}}, [{:stop_session, "s1", :client_error}]} =
               PlaybackAttempt.resolve(recovering, select, {:error, :busy}, @now)

      assert {%{error: {:transcode, :interrupted}}, [{:stop_session, "s1", :client_error}]} =
               PlaybackAttempt.client_failed(recovering, :session, params)
    end
  end

  describe "alternative playback" do
    test "compatible playback starts a new attempt with its own recovery when offered" do
      attempt = %{with_report(streaming()) | recovery_used?: true}

      assert PlaybackAttempt.play_compatible(attempt) == {attempt, []}

      offered = %{attempt | compatible_available?: true}

      assert {next, [{:select_plan, {:recovery, 0}, 3, _, _}]} =
               PlaybackAttempt.play_compatible(offered)

      assert next.id != offered.id
      assert next.recovery_used?
    end

    test "the original file plays directly without any later recovery" do
      attempt = with_report(streaming())

      assert PlaybackAttempt.play_original(%{attempt | file_id: nil}) ==
               {%{attempt | file_id: nil}, []}

      assert {^attempt, [effect]} = PlaybackAttempt.play_original(attempt)
      assert effect == {:prepare_original, 3}

      assert {original, [{:stop_session, "s1", :version_selected}]} =
               PlaybackAttempt.resolve(attempt, effect, {:ok, :direct}, @now)

      assert %{phase: :ready, session: nil, plan: nil, report: nil, recovery_used?: true} =
               original

      assert original.id != attempt.id

      assert {%{error: {:preparation, :missing}}, []} =
               PlaybackAttempt.resolve(attempt, effect, {:error, :missing}, @now)
    end

    defp refreshing do
      {requested, [effect]} = PlaybackAttempt.refresh(checking())
      {requested, effect}
    end

    test "an inspection refresh is requested once and its acceptance starts the wait" do
      {requested, effect} = refreshing()

      assert effect == {:refresh_inspection, 3}
      assert requested.refresh == :requested
      assert PlaybackAttempt.refresh(requested) == {requested, []}

      assert {^requested, [{:schedule_refresh_timeout, 3, 120_000}]} =
               PlaybackAttempt.resolve(requested, effect, :ok, @now)
    end

    test "a rejected refresh keeps the playback error and explains why" do
      {requested, effect} = refreshing()
      failed = %{requested | phase: :error, error: {:preparation, :detection_unknown}}

      assert {%{refresh: {:rejected, :missing}, error: {:preparation, :detection_unknown}}, []} =
               PlaybackAttempt.resolve(failed, effect, {:error, :missing}, @now)
    end

    test "a refresh rejected for being too soon can be requested again" do
      {requested, effect} = refreshing()
      {limited, []} = PlaybackAttempt.resolve(requested, effect, {:error, :refresh_limited}, @now)

      assert limited.refresh == {:rejected, :refresh_limited}

      assert {%{refresh: :requested}, [{:refresh_inspection, 3}]} =
               PlaybackAttempt.refresh(limited)

      {other, _} = PlaybackAttempt.resolve(requested, effect, {:error, :forbidden}, @now)
      assert PlaybackAttempt.refresh(other) == {other, []}
    end

    test "a successful analysis selects the file again, as the retry button does" do
      {requested, _} = refreshing()

      assert {next, [{:load_candidates, 3, nil}]} =
               PlaybackAttempt.inspection_finished(requested, 3, :succeeded)

      assert next.refresh == :succeeded
      assert next.file_id == 3
      assert next.id != requested.id
    end

    test "a failed analysis keeps the playback error and reports why" do
      {requested, _} = refreshing()
      failed = %{requested | phase: :error, error: {:preparation, :detection_unknown}}

      assert {%{refresh: {:failed, :timeout}, error: {:preparation, :detection_unknown}}, []} =
               PlaybackAttempt.inspection_finished(failed, 3, {:failed, :timeout})
    end

    test "giving up on a slow analysis only applies while it is awaited" do
      {requested, _} = refreshing()

      assert {%{refresh: :timed_out}, []} = PlaybackAttempt.refresh_timed_out(requested, 3)
      assert PlaybackAttempt.refresh_timed_out(requested, 4) == {requested, []}

      {done, _} = PlaybackAttempt.inspection_finished(requested, 3, :succeeded)
      assert PlaybackAttempt.refresh_timed_out(done, 3) == {done, []}
    end

    test "notices about another file or without a request are ignored" do
      {requested, _} = refreshing()
      idle = checking()

      assert PlaybackAttempt.inspection_finished(requested, 4, :succeeded) == {requested, []}
      assert PlaybackAttempt.inspection_finished(idle, 3, :succeeded) == {idle, []}
      assert PlaybackAttempt.inspection_finished(idle, 3, {:failed, :timeout}) == {idle, []}
    end
  end

  describe "the displayed stream" do
    test "pauses, resumes and ends only for its own session" do
      attempt = %{streaming() | stream_paused?: false}

      assert PlaybackAttempt.pause(attempt, "old") == {attempt, []}
      assert {%{stream_paused?: true}, []} = PlaybackAttempt.pause(attempt, "s1")

      assert PlaybackAttempt.ended(attempt, %{"session_id" => "old"}) == {attempt, []}
      assert PlaybackAttempt.ended(attempt, %{"file_id" => "3"}) == {attempt, []}

      assert {%{stream_paused?: true}, [{:stop_session, "s1", :ended}]} =
               PlaybackAttempt.ended(attempt, %{"session_id" => "s1"})
    end

    test "a resume restarts an expired session from the reported position" do
      attempt = streaming()
      params = %{"session_id" => "s1", "position_ms" => "5000"}

      assert PlaybackAttempt.resume(attempt, %{params | "session_id" => "old"}) == {attempt, []}
      assert PlaybackAttempt.resume(preparing(), params) |> elem(1) == []

      assert {^attempt, [effect]} = PlaybackAttempt.resume(attempt, params)
      assert effect == {:resume_session, "s1", 5000}
      assert {%{stream_paused?: false}, []} = PlaybackAttempt.resolve(attempt, effect, :ok, @now)

      assert PlaybackAttempt.resolve(attempt, effect, {:error, :not_found}, @now) ==
               {attempt, [{:deliver, 3, @plan, 5000, :session_replaced, :keep}]}

      invalid = {:resume_session, "s1", nil}

      assert PlaybackAttempt.resolve(attempt, invalid, {:error, :not_found}, @now) ==
               {attempt, []}
    end

    test "playing? recognizes only the playback in progress" do
      attempt = streaming()
      assert PlaybackAttempt.playing?(attempt, %{"session_id" => "s1"})
      refute PlaybackAttempt.playing?(attempt, %{"session_id" => "old"})
      refute PlaybackAttempt.playing?(attempt, %{"file_id" => "3"})

      direct = %{attempt | session: nil}
      assert PlaybackAttempt.playing?(direct, %{"file_id" => "3"})

      refute PlaybackAttempt.playing?(%{direct | error: {:transcode, :interrupted}}, %{
               "file_id" => "3"
             })

      refute PlaybackAttempt.playing?(direct, %{})
    end

    test "a reset starts empty and stops the displayed session" do
      assert {%PlaybackAttempt{} = empty, [{:stop_session, "s1", :version_selected}]} =
               PlaybackAttempt.reset(streaming())

      assert empty == PlaybackAttempt.new()
    end
  end

  describe "switching the audio track" do
    @tracks [%{kind: :audio, index: 1}, %{kind: :audio, index: 2}]
    @switch %{
      "session_id" => "s1",
      "audio_index" => "2",
      "position_ms" => "5000",
      "playing" => true
    }

    defp dubbed, do: %{streaming() | plan: Map.put(@plan, :audio_index, 1), audio_tracks: @tracks}

    test "starts a new attempt for the track at the browser's position and play state" do
      attempt = dubbed()

      assert {next, [stop, load]} = PlaybackAttempt.select_audio(attempt, @switch)
      assert stop == {:stop_session, "s1", :version_selected}
      assert load == {:load_candidates, 3, 2}
      assert next.id != attempt.id
      assert next.start == %{position_ms: 5000, paused: false}

      tracks = [%{kind: :video, index: 0} | @tracks]
      source = %{duration_ms: 60_000, tracks: tracks, subtitles: []}
      {checking, _} = PlaybackAttempt.resolve(next, load, {:ok, source, [@candidate]}, @now)
      assert checking.audio_tracks == @tracks

      # The stored checkpoint lags the position the switch was asked at.
      stale = %{"position_ms" => 1000, "paused" => true}
      report = %{"generation" => checking.probe.generation, "initial" => stale}
      {checking, [select]} = PlaybackAttempt.report(checking, report)
      {_, effects} = PlaybackAttempt.resolve(checking, select, {:ok, @plan}, @now)

      assert {:deliver, 3, @plan, 5000, :version_selected, true} in effects
    end

    test "a retry or an analysis of the same file keeps the chosen track" do
      attempt = %{dubbed() | plan: Map.put(@plan, :audio_index, 2)}

      assert {_, [_stop, {:load_candidates, 3, 2}]} = PlaybackAttempt.select(attempt, 3)
      assert {_, [_stop, {:load_candidates, 4, nil}]} = PlaybackAttempt.select(attempt, 4)

      {requested, _} = PlaybackAttempt.refresh(%{attempt | session: nil})

      assert {_, [{:load_candidates, 3, 2}]} =
               PlaybackAttempt.inspection_finished(requested, 3, :succeeded)
    end

    test "ignores the current, unknown or invalid track and other sessions" do
      attempt = dubbed()

      for params <- [
            %{@switch | "audio_index" => "1"},
            %{@switch | "audio_index" => "9"},
            %{@switch | "audio_index" => "spanish"},
            %{@switch | "session_id" => "old"},
            %{@switch | "position_ms" => "70000"}
          ] do
        assert PlaybackAttempt.select_audio(attempt, params) == {attempt, []}
      end

      assert PlaybackAttempt.select_audio(preparing(), @switch) |> elem(1) == []
    end
  end

  describe "a capability report" do
    test "asks for the requested plan only when it answers the current probe" do
      attempt = checking()
      report = %{"generation" => attempt.probe.generation, "preference" => "auto"}

      assert PlaybackAttempt.report(attempt, %{report | "generation" => "stale"}) == {attempt, []}
      assert PlaybackAttempt.report(%{attempt | phase: :ready}, report) |> elem(1) == []

      assert {^attempt, [{:select_plan, :requested, 3, [@candidate], ^report}]} =
               PlaybackAttempt.report(attempt, report)
    end

    test "an accepted plan is delivered from the start and checks for a compatible alternative" do
      attempt = checking()
      report = %{"generation" => attempt.probe.generation, "preference" => "auto"}
      {_, [effect]} = PlaybackAttempt.report(attempt, report)
      plan = %{mode: :direct, transport: :file}

      assert {accepted, effects} = PlaybackAttempt.resolve(attempt, effect, {:ok, plan}, @now)
      assert accepted.probe == nil
      assert accepted.plan == plan
      assert accepted.report == report

      compatible = Map.put(report, "preference", "compatible")

      assert effects == [
               {:select_plan, {:compatible_check, plan}, 3, [@candidate], compatible},
               {:deliver, 3, plan, 0, :version_selected, :keep}
             ]

      [check | _] = effects
      remux = %{mode: :remux, transport: :hls}

      assert {%{compatible_available?: true}, []} =
               PlaybackAttempt.resolve(accepted, check, {:ok, remux}, @now)

      assert {%{compatible_available?: false}, []} =
               PlaybackAttempt.resolve(accepted, check, {:ok, plan}, @now)

      assert {%{compatible_available?: false}, []} =
               PlaybackAttempt.resolve(accepted, check, {:error, :unsupported}, @now)
    end

    test "a chosen start outranks the browser's hint and is dropped past the file's end" do
      source = {:ok, %{duration_ms: 60_000, tracks: [], subtitles: []}, [@candidate]}
      plan = %{mode: :direct, transport: :file}

      for {position, delivered} <- [{45_000, 45_000}, {60_000, 10_000}] do
        start = %{position_ms: position, paused: false}
        {attempt, [effect]} = PlaybackAttempt.select(PlaybackAttempt.new(), 3, start)
        {attempt, _} = PlaybackAttempt.resolve(attempt, effect, source, @now)
        hint = %{"position_ms" => 10_000, "paused" => true}
        report = %{"generation" => attempt.probe.generation, "initial" => hint}
        {attempt, [effect]} = PlaybackAttempt.report(attempt, report)

        assert {_, [_check, {:deliver, 3, ^plan, ^delivered, :version_selected, _}]} =
                 PlaybackAttempt.resolve(attempt, effect, {:ok, plan}, @now)
      end
    end

    test "an invalid report is ignored and a negotiation error fails the attempt" do
      attempt = checking()
      {_, [effect]} = PlaybackAttempt.report(attempt, %{"generation" => attempt.probe.generation})

      assert PlaybackAttempt.resolve(attempt, effect, {:error, :invalid_report}, @now) ==
               {attempt, []}

      assert {%{error: {:preparation, :unsupported}}, []} =
               PlaybackAttempt.resolve(attempt, effect, {:error, :unsupported}, @now)
    end
  end
end
