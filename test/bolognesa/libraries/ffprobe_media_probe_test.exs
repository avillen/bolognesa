defmodule Bolognesa.Libraries.FfprobeMediaProbeTest do
  alias ExUnit.CaptureLog
  use ExUnit.Case, async: false
  alias Bolognesa.Infrastructure.LocalSourcePath

  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Infrastructure.Services.BoundedCommand
  alias Bolognesa.Libraries.Infrastructure.Services.FfprobeMediaProbe

  setup do
    root = Path.join(System.tmp_dir!(), "probe-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    previous = Application.get_env(:bolognesa, :library_roots)
    Application.put_env(:bolognesa, :library_roots, [root])

    {:ok, canonical_root} =
      LocalSourcePath.canonical_directory(root)

    on_exit(fn ->
      Application.put_env(:bolognesa, :library_roots, previous)
      File.rm_rf!(root)
    end)

    %{root: canonical_root}
  end

  test "passes an absolute path with spaces and dash prefix as one argument", %{root: root} do
    path = Path.join(root, "-my movie.mkv")
    File.write!(path, "video")
    executable = fake(root, "printf '{\"format\":{\"format_name\":\"matroska\"},\"streams\":[]}'")

    assert {:ok, %{format: "matroska"}} =
             FfprobeMediaProbe.inspect(library(root), file(path, root), executable: executable)
  end

  test "accepts the stored microsecond precision for an unchanged file", %{root: root} do
    path = Path.join(root, "unchanged.mkv")
    File.write!(path, "video")
    executable = fake(root, "printf '{\"format\":{\"format_name\":\"matroska\"},\"streams\":[]}'")
    observed = file(path, root)
    persisted = %{observed | modified_at: %{observed.modified_at | microsecond: {0, 6}}}

    assert {:ok, %{format: "matroska"}} =
             FfprobeMediaProbe.inspect(library(root), persisted, executable: executable)
  end

  test "suppresses tool diagnostics so successful JSON stays parseable", %{root: root} do
    path = Path.join(root, "diagnostic.mkv")
    File.write!(path, "video")

    executable =
      fake(
        root,
        "if [ \"$2\" != quiet ]; then printf diagnostic >&2; fi\nprintf '{\"format\":{\"format_name\":\"matroska\"},\"streams\":[]}'"
      )

    assert {:ok, %{format: "matroska"}} =
             FfprobeMediaProbe.inspect(library(root), file(path, root), executable: executable)
  end

  test "requests attached picture disposition when inspecting music", %{root: root} do
    path = Path.join(root, "song.mp3")
    File.write!(path, "audio")

    executable =
      fake(
        root,
        "case \"$*\" in *stream_disposition=attached_pic*) ;; *) exit 7 ;; esac\nprintf '{\"format\":{\"format_name\":\"mp3\"},\"streams\":[{\"codec_type\":\"audio\",\"codec_name\":\"mp3\",\"channels\":2},{\"codec_type\":\"video\",\"codec_name\":\"mjpeg\",\"width\":0,\"height\":0,\"disposition\":{\"attached_pic\":1}}]}'"
      )

    assert {:ok, %{tracks: [%{kind: :audio, codec: "mp3", channels: 2}]}} =
             FfprobeMediaProbe.inspect(library(root, :music), file(path, root),
               executable: executable
             )
  end

  test "recovers music MP3 misdetected as MPEG or FLV without accepting other invalid formats", %{
    root: root
  } do
    path = Path.join(root, "misdetected.mp3")
    File.write!(path, "audio")

    invalid =
      ~s({"format":{"format_name":"mpeg","duration":"7.600000"},"streams":[{"codec_type":"audio","codec_name":"mp3","channels":0}]})

    valid =
      ~s({"format":{"format_name":"mp3","duration":"263.765333"},"streams":[{"codec_type":"audio","codec_name":"mp3","channels":2}]})

    executable =
      fake(
        root,
        "case \"$*\" in *'-f mp3'*) printf '%s' '#{valid}' ;; *) printf '%s' '#{invalid}' ;; esac"
      )

    assert {:ok, %{format: "mp3", duration_ms: 263_765, tracks: [%{channels: 2}]}} =
             FfprobeMediaProbe.inspect(library(root, :music), file(path, root),
               executable: executable
             )

    flv = String.replace(invalid, ~s("mpeg"), ~s("flv"))

    flv_probe =
      fake(
        root,
        "case \"$*\" in *'-f mp3'*) printf '%s' '#{valid}' ;; *) printf '%s' '#{flv}' ;; esac"
      )

    assert {:ok, %{format: "mp3", tracks: [%{channels: 2}]}} =
             FfprobeMediaProbe.inspect(library(root, :music), file(path, root),
               executable: flv_probe
             )

    mixed_case = Path.join(root, "misdetected.Mp3")
    File.write!(mixed_case, "audio")

    assert {:ok, %{format: "mp3"}} =
             FfprobeMediaProbe.inspect(library(root, :music), file(mixed_case, root),
               executable: executable
             )

    assert {:error, :invalid_output} =
             FfprobeMediaProbe.inspect(library(root, :movie), file(path, root),
               executable: executable
             )

    other = Path.join(root, "other.flac")
    File.write!(other, "audio")

    assert {:error, :invalid_output} =
             FfprobeMediaProbe.inspect(library(root, :music), file(other, root),
               executable: executable
             )

    jpeg =
      ~s({"format":{"format_name":"jpeg_pipe"},"streams":[{"codec_type":"video","codec_name":"mjpeg","width":100,"height":99}]})

    image_probe =
      fake(
        root,
        "case \"$*\" in *'-f mp3'*) printf '%s' '#{valid}' ;; *) printf '%s' '#{jpeg}' ;; esac"
      )

    assert {:error, :invalid_output} =
             FfprobeMediaProbe.inspect(library(root, :music), file(path, root),
               executable: image_probe
             )
  end

  test "rejects failed MP3 recovery and files changed during recovery", %{root: root} do
    path = Path.join(root, "changing.mp3")
    File.write!(path, "audio")

    invalid =
      ~s({"format":{"format_name":"mpeg"},"streams":[{"codec_type":"audio","channels":0}]})

    valid =
      ~s({"format":{"format_name":"mp3"},"streams":[{"codec_type":"audio","codec_name":"mp3","channels":2}]})

    failed =
      fake(root, "case \"$*\" in *'-f mp3'*) exit 7 ;; *) printf '%s' '#{invalid}' ;; esac")

    assert {:error, :unreadable, :ffprobe} =
             FfprobeMediaProbe.inspect(library(root, :music), file(path, root),
               executable: failed
             )

    timeout =
      fake(root, "case \"$*\" in *'-f mp3'*) sleep 1 ;; *) printf '%s' '#{invalid}' ;; esac")

    assert {:error, :timeout} =
             FfprobeMediaProbe.inspect(library(root, :music), file(path, root),
               executable: timeout,
               timeout_ms: 100
             )

    changed =
      fake(
        root,
        "case \"$*\" in *'-f mp3'*) printf x >> '#{path}'; printf '%s' '#{valid}' ;; *) printf '%s' '#{invalid}' ;; esac"
      )

    assert {:error, :source_changed} =
             FfprobeMediaProbe.inspect(library(root, :music), file(path, root),
               executable: changed
             )
  end

  test "probes by stream type when embedded fonts make the output too large", %{root: root} do
    path = Path.join(root, "fonts.mkv")
    File.write!(path, "video")

    aac = %{
      index: 2,
      codec_type: "audio",
      codec_name: "aac",
      channels: 2,
      extradata: "\n00000000: 1190                                     ..\n"
    }

    video = probe_json([%{index: 0, codec_type: "video", codec_name: "h264"}])
    audio = probe_json([aac])
    subtitle = probe_json([%{index: 1, codec_type: "subtitle", codec_name: "ass"}])
    executable = fake(root, by_type(video, "printf '%s' '#{audio}'", subtitle))

    assert {:ok, %{format: "matroska", tracks: tracks}} =
             FfprobeMediaProbe.inspect(library(root), file(path, root), executable: executable)

    assert [
             %{index: 0, kind: :video},
             %{index: 1, kind: :subtitle},
             %{index: 2, kind: :audio, codec_string: "mp4a.40.2"}
           ] = tracks

    for {audio_command, expected} <- [
          {"exit 7", {:error, :unreadable, :ffprobe}},
          {"head -c 262145 /dev/zero", {:error, :invalid_output}},
          {"printf broken", {:error, :invalid_output}}
        ] do
      executable = fake(root, by_type(video, audio_command, subtitle))

      assert FfprobeMediaProbe.inspect(library(root), file(path, root), executable: executable) ==
               expected
    end
  end

  test "reports an ancestor directory without read permission as unsafe", %{root: root} do
    directory = Path.join(root, "season")
    File.mkdir_p!(directory)
    path = Path.join(directory, "episode.mkv")
    File.write!(path, "video")
    observed = file(path, root)
    executable = fake(root, "printf '{\"format\":{},\"streams\":[]}'")
    File.chmod!(directory, 0o000)

    try do
      assert {:error, :unsafe_entry} =
               FfprobeMediaProbe.inspect(library(root), observed, executable: executable)
    after
      File.chmod!(directory, 0o700)
    end
  end

  test "rejects descendant symlinks and changed observations", %{root: root} do
    target = Path.join(root, "target.mkv")
    File.write!(target, "video")
    File.ln_s!(target, Path.join(root, "link.mkv"))
    executable = fake(root, "printf '{\"format\":{},\"streams\":[]}'")

    assert {:error, :unsafe_entry} =
             FfprobeMediaProbe.inspect(library(root), file(Path.join(root, "link.mkv"), root),
               executable: executable
             )

    changed = %{file(target, root) | size_bytes: 1}

    assert {:error, :source_changed} =
             FfprobeMediaProbe.inspect(library(root), changed, executable: executable)
  end

  test "returns safe errors for tool failure, timeout and excess output", %{root: root} do
    assert {:error, :failed} = BoundedCommand.run(fake(root, "exit 7"), [], 5_000, 100)

    assert {:error, :too_large} =
             BoundedCommand.run(fake(root, "printf '123456789'"), [], 5_000, 3)

    pid_file = Path.join(root, "sleeper.pid")
    sleeper = fake(root, "echo $$ > '#{pid_file}'\nexec sleep 30")
    assert {:error, :timeout} = BoundedCommand.run(sleeper, [], 1_000, 100)
    pid = pid_file |> File.read!() |> String.trim()
    assert Enum.any?(1..50, fn _ -> process_gone?(pid) or (Process.sleep(10) && false) end)

    assert {:error, :tool_unavailable} =
             BoundedCommand.run(Path.join(root, "absent"), [], 100, 100)
  end

  test "runs tools at the lowest CPU and IO priority", %{root: root} do
    assert {:ok, "19\n"} = BoundedCommand.run(fake(root, "exec nice"), [], 5_000, 100)

    if System.find_executable("ionice") do
      assert {:ok, "idle\n"} = BoundedCommand.run(fake(root, "ionice -p $$"), [], 5_000, 100)
    end
  end

  test "retains a bounded ffprobe failure stage while keeping the public probe quiet", %{
    root: root
  } do
    path = Path.join(root, "private-series-episode.mkv")
    File.write!(path, "video")
    observed = file(path, root)
    executable = fake(root, "exit 7")
    formatter = Application.fetch_env!(:logger, :default_formatter)

    log =
      CaptureLog.capture_log(formatter ++ [level: :warning], fn ->
        assert {:error, :unreadable, :ffprobe} =
                 FfprobeMediaProbe.inspect(library(root), %{observed | id: 42},
                   executable: executable
                 )
      end)

    assert log == ""
  end

  test "passes non UTF-8 path bytes unchanged when supported by the runtime", %{root: root} do
    path = root <> "/" <> <<255, 46, 109, 107, 118>>
    executable = fake(root, "printf '{\"format\":{},\"streams\":[]}'")

    case File.write(path, "video") do
      :ok ->
        assert {:ok, %Bolognesa.Libraries.Domain.ValueObjects.Inspection.TechnicalMedia{}} =
                 FfprobeMediaProbe.inspect(library(root), file(path, root),
                   executable: executable
                 )

      {:error, :eilseq} ->
        observed = %MediaFile{
          relative_path: <<255, 46, 109, 107, 118>>,
          size_bytes: 5,
          modified_at: DateTime.utc_now()
        }

        assert {:error, :unreadable, _stage} =
                 FfprobeMediaProbe.inspect(library(root), observed, executable: executable)
    end
  end

  test "detects a file changed while ffprobe runs", %{root: root} do
    path = Path.join(root, "changing.mkv")
    File.write!(path, "video")
    executable = fake(root, "printf x >> '#{path}'\nprintf '{\"format\":{},\"streams\":[]}'")

    assert {:error, :source_changed} =
             FfprobeMediaProbe.inspect(library(root), file(path, root), executable: executable)
  end

  test "rejects a registered source redirected before probing", %{root: root} do
    source = Path.join(root, "registered")
    other = Path.join(root, "other")
    File.mkdir_p!(source)
    File.mkdir_p!(other)
    File.write!(Path.join(source, "movie.mkv"), "video")
    File.write!(Path.join(other, "movie.mkv"), "video")
    observed = file(Path.join(source, "movie.mkv"), source)
    File.rename!(source, source <> "-old")
    File.ln_s!(other, source)
    executable = fake(root, "printf '{\"format\":{},\"streams\":[]}'")

    assert {:error, :source_changed} =
             FfprobeMediaProbe.inspect(library(source), observed, executable: executable)
  end

  test "rejects a registered source with a redirected ancestor", %{root: root} do
    ancestor = Path.join(root, "ancestor")
    source = Path.join(ancestor, "registered")
    replacement = Path.join(root, "replacement")
    File.mkdir_p!(source)
    File.mkdir_p!(Path.join(replacement, "registered"))
    File.write!(Path.join(source, "movie.mkv"), "video")
    File.write!(Path.join(replacement, "registered/movie.mkv"), "video")
    observed = file(Path.join(source, "movie.mkv"), source)
    File.rename!(ancestor, ancestor <> "-old")
    File.ln_s!(replacement, ancestor)
    executable = fake(root, "printf '{\"format\":{},\"streams\":[]}'")

    assert {:error, :source_changed} =
             FfprobeMediaProbe.inspect(library(source), observed, executable: executable)
  end

  defp probe_json(streams),
    do: Jason.encode!(%{format: %{format_name: "matroska"}, streams: streams})

  defp by_type(video, audio_command, subtitle) do
    """
    case "$*" in
      *'-select_streams v'*) printf '%s' '#{video}' ;;
      *'-select_streams a'*) #{audio_command} ;;
      *'-select_streams s'*) printf '%s' '#{subtitle}' ;;
      *) head -c 262145 /dev/zero ;;
    esac
    """
  end

  defp process_gone?(pid),
    do: match?({_, s} when s != 0, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))

  defp fake(root, body) do
    path = Path.join(root, "probe-#{System.unique_integer([:positive])}")
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o700)
    path
  end

  defp library(root, content_type \\ nil),
    do: %Library{id: 1, name: "Test", path: root, content_type: content_type}

  defp file(path, root) do
    {:ok, stat} = File.stat(path, time: :posix)
    {:ok, modified_at} = DateTime.from_unix(stat.mtime)

    %MediaFile{
      relative_path: String.replace_prefix(path, root <> "/", ""),
      size_bytes: stat.size,
      modified_at: modified_at
    }
  end
end
