defmodule Bolognesa.Playback.VideoEncoderTest do
  use ExUnit.Case, async: false
  import ExUnit.CaptureLog

  alias Bolognesa.Playback.Infrastructure.TranscodeManager.VideoEncoder

  setup do
    directory =
      Path.join(System.tmp_dir!(), "encoder-probe-#{System.unique_integer([:positive])}")

    File.mkdir_p!(directory)
    previous = Application.get_env(:bolognesa, :ffmpeg_executable)
    handler = {__MODULE__, make_ref()}
    test = self()

    :ok =
      :telemetry.attach(
        handler,
        [:bolognesa, :playback, :encoder, :probed],
        fn _event, measurements, metadata, _ -> send(test, {:probed, measurements, metadata}) end,
        nil
      )

    on_exit(fn ->
      :telemetry.detach(handler)
      File.rm_rf!(directory)

      if previous,
        do: Application.put_env(:bolognesa, :ffmpeg_executable, previous),
        else: Application.delete_env(:bolognesa, :ffmpeg_executable)
    end)

    %{directory: directory}
  end

  test "software needs no probe" do
    assert VideoEncoder.probe(:software) == :software
    refute_received {:probed, _, _}
  end

  test "a hardware backend is kept when its probe encode succeeds", %{directory: directory} do
    fake_ffmpeg(directory, "exit 0")

    assert VideoEncoder.probe(:rkmpp) == :rkmpp
    assert_received {:probed, %{count: 1}, %{encoder: :rkmpp, result: :ready}}
  end

  test "a failed probe falls back to libx264 and reports it", %{directory: directory} do
    fake_ffmpeg(directory, "echo 'No VA display found' >&2\nexit 1")

    capture_log(fn -> assert VideoEncoder.probe(:vaapi) == :software end)
    assert_received {:probed, %{count: 1, duration_ms: ms}, %{encoder: :vaapi, result: :failed}}
    assert ms >= 0
  end

  test "a probe that never exits is killed and falls back to libx264", %{directory: directory} do
    fake_ffmpeg(directory, "exec sleep 30")

    capture_log(fn -> assert VideoEncoder.probe(:rkmpp, 100) == :software end)
    assert_received {:probed, _, %{encoder: :rkmpp, result: :timeout}}
  end

  test "a missing FFmpeg falls back to libx264", %{directory: directory} do
    Application.put_env(:bolognesa, :ffmpeg_executable, Path.join(directory, "missing"))

    capture_log(fn -> assert VideoEncoder.probe(:vaapi) == :software end)
    assert_received {:probed, _, %{encoder: :vaapi, result: :tool_unavailable}}
  end

  test "hardware backends convert to Main and software to Constrained Baseline" do
    assert VideoEncoder.h264_profile(:software) == :constrained_baseline
    assert VideoEncoder.h264_profile(:vaapi) == :main
    assert VideoEncoder.h264_profile(:rkmpp) == :main
  end

  # Childless, so the probe owns the only process it has to wait for.
  defp fake_ffmpeg(directory, body) do
    executable = Path.join(directory, "fake-ffmpeg")
    File.write!(executable, "#!/bin/sh\n#{body}\n")
    File.chmod!(executable, 0o700)
    Application.put_env(:bolognesa, :ffmpeg_executable, executable)
  end
end
