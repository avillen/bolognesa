defmodule Bolognesa.Playback.FfmpegArgsTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan
  alias Bolognesa.Playback.Domain.ValueObjects.MediaConfiguration
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegArgs

  test "audio strategy copies video and converts audio to AAC" do
    args = FfmpegArgs.for(plan(:audio_conversion), "/movies/original.mkv", "/tmp/session", 0)
    assert "-re" in args
    assert "-nostats" in args
    assert ["-progress", "pipe:1"] in Enum.chunk_every(args, 2, 1, :discard)
    assert ["-stats_period", "1"] in Enum.chunk_every(args, 2, 1, :discard)
    assert Enum.chunk_every(args, 2, 1, :discard) |> Enum.member?(["-c:v", "copy"])
    assert Enum.chunk_every(args, 2, 1, :discard) |> Enum.member?(["-c:a", "aac"])
    assert Enum.chunk_every(args, 2, 1, :discard) |> Enum.member?(["-ac", "2"])
    assert List.last(args) == "/tmp/session/index.m3u8"
  end

  test "both strategies build an initial cushion while retaining paced sliding output" do
    for strategy <- [:audio_conversion, :full_conversion] do
      args = FfmpegArgs.for(plan(strategy), "/movies/input.mkv", "/tmp/session", 0)
      pairs = Enum.chunk_every(args, 2, 1, :discard)
      assert ["-readrate_initial_burst", "12"] in pairs
      assert "-re" in args
      assert ["-hls_list_size", "12"] in pairs
    end
  end

  test "encoder threads default to two and follow the configured count" do
    pairs = fn opts ->
      FfmpegArgs.for(plan(:full_conversion), "/movies/input.mkv", "/tmp/session", 0, opts)
      |> Enum.chunk_every(2, 1, :discard)
    end

    assert ["-threads", "2"] in pairs.([])
    assert ["-threads", "4"] in pairs.(threads: 4)
    assert ["-threads", "0"] in pairs.(threads: 0)

    refute "-threads" in FfmpegArgs.for(plan(:audio_conversion), "/m.mkv", "/tmp/s", 0,
             threads: 4
           )
  end

  test "video strategy encodes H.264 and AAC with browser pixel format" do
    args = FfmpegArgs.for(plan(:full_conversion), "/movies/original.avi", "/tmp/session", 12_000)
    assert Enum.chunk_every(args, 2, 1, :discard) |> Enum.member?(["-c:v", "libx264"])
    assert Enum.chunk_every(args, 2, 1, :discard) |> Enum.member?(["-pix_fmt", "yuv420p"])
    assert Enum.chunk_every(args, 2, 1, :discard) |> Enum.member?(["-ss", "12.000"])

    assert Enum.chunk_every(args, 2, 1, :discard)
           |> Enum.member?(["-hls_flags", "delete_segments+temp_file"])
  end

  test "negotiated plans map absolute indexes and transform each stream independently" do
    for {mode, {video_codec, audio_codec}} <- [
          remux: {"copy", "copy"},
          audio_conversion: {"copy", "aac"},
          video_conversion: {"libx264", "copy"},
          full_conversion: {"libx264", "aac"}
        ] do
      plan = plan(mode)

      pairs =
        FfmpegArgs.for(plan, "/movies/original.mkv", "/tmp/session", 12_000)
        |> Enum.chunk_every(2, 1, :discard)

      assert ["-map", "0:3"] in pairs
      assert ["-map", "0:7"] in pairs
      assert ["-c:v", video_codec] in pairs
      assert ["-c:a", audio_codec] in pairs
      assert ["-ss", "12.000"] in pairs

      if video_codec == "libx264" do
        assert ["-profile:v", "baseline"] in pairs
        assert ["-level:v", "4.1"] in pairs
        assert ["-maxrate:v", "8M"] in pairs
        assert ["-bufsize:v", "16M"] in pairs
        assert ["-vf", "scale=1920:1080:flags=fast_bilinear"] in pairs
        assert ["-r", "30.0"] in pairs
      end

      if audio_codec == "aac" do
        assert ["-profile:a", "aac_low"] in pairs
        assert ["-ar", "48000"] in pairs
      end
    end
  end

  test "software encoding keeps the libx264 arguments" do
    full = plan(:full_conversion)
    args = FfmpegArgs.for(full, "/m.mkv", "/tmp/s", 0)
    assert args == FfmpegArgs.for(full, "/m.mkv", "/tmp/s", 0, encoder: :software)

    video =
      ~w[-c:v libx264 -preset ultrafast -crf 25 -pix_fmt yuv420p -threads 2] ++
        ~w[-force_key_frames expr:gte(t,n_forced*4) -profile:v baseline -level:v 4.1] ++
        ~w[-maxrate:v 8M -bufsize:v 16M -vf scale=1920:1080:flags=fast_bilinear -r 30.0]

    assert video in sublists(args, length(video))
    refute "-vaapi_device" in args
  end

  test "hardware encoders keep the envelope with segment-aligned key frames" do
    full = plan(:full_conversion)

    for {encoder, codec} <- [vaapi: "h264_vaapi", rkmpp: "h264_rkmpp"] do
      args = FfmpegArgs.for(full, "/m.mkv", "/tmp/s", 0, encoder: encoder, threads: 4)

      pairs = Enum.chunk_every(args, 2, 1, :discard)
      assert ["-c:v", codec] in pairs
      assert ["-profile:v", "main"] in pairs
      assert ["-level:v", "4.1"] in pairs
      assert ["-b:v", "6M"] in pairs
      assert ["-maxrate:v", "8M"] in pairs
      assert ["-bufsize:v", "16M"] in pairs
      assert ["-force_key_frames", "expr:gte(t,n_forced*4)"] in pairs
      assert ["-r", "30.0"] in pairs
      assert ["-c:a", "aac"] in pairs
      refute "-threads" in args
      refute "libx264" in args
    end

    vaapi = FfmpegArgs.for(full, "/m.mkv", "/tmp/s", 0, encoder: :vaapi)
    # The device is a global option, so it must precede the input.
    assert ["-vaapi_device", "/dev/dri/renderD128", "-i"] in sublists(vaapi, 3)
    filter = "scale=1920:1080:flags=fast_bilinear,format=nv12,hwupload"
    assert ["-vf", filter] in sublists(vaapi, 2)

    rkmpp = FfmpegArgs.for(full, "/m.mkv", "/tmp/s", 0, encoder: :rkmpp)
    assert ["-pix_fmt", "nv12"] in Enum.chunk_every(rkmpp, 2, 1, :discard)
    refute "-vaapi_device" in rkmpp
  end

  test "copied video ignores the encoder backend" do
    for mode <- [:remux, :audio_conversion], encoder <- [:vaapi, :rkmpp] do
      assert FfmpegArgs.for(plan(mode), "/m.mkv", "/tmp/s", 0, encoder: encoder) ==
               FfmpegArgs.for(plan(mode), "/m.mkv", "/tmp/s", 0)
    end
  end

  test "the probe encodes one synthetic second with the backend's arguments" do
    args = FfmpegArgs.probe(:vaapi)
    pairs = Enum.chunk_every(args, 2, 1, :discard)
    assert ["-f", "lavfi"] in pairs
    assert ["-t", "1"] in pairs
    assert ["-c:v", "h264_vaapi"] in pairs
    assert ["-vaapi_device", "/dev/dri/renderD128"] in pairs
    assert Enum.take(args, -3) == ["-f", "null", "-"]
    assert ["-c:v", "h264_rkmpp"] in Enum.chunk_every(FfmpegArgs.probe(:rkmpp), 2, 1, :discard)
  end

  defp sublists(list, size), do: Enum.chunk_every(list, size, 1, :discard)

  test "negotiated silent output has no audio map or encoder" do
    plan = plan(:video_conversion)

    plan = %{
      plan
      | audio_index: nil,
        audio_action: :absent,
        configuration: %{plan.configuration | audio: nil}
    }

    args = FfmpegArgs.for(plan, "/movies/silent.mkv", "/tmp/session", 0)
    pairs = Enum.chunk_every(args, 2, 1, :discard)
    assert "-an" in args
    refute ["-map", "0:7"] in pairs
    refute "-c:a" in args
  end

  defp plan(mode) do
    %DeliveryPlan{
      revision: 1,
      video_index: 3,
      audio_index: 7,
      mode: mode,
      video_action: if(mode in [:remux, :audio_conversion], do: :copy, else: :h264),
      audio_action: if(mode in [:remux, :video_conversion], do: :copy, else: :aac),
      transport: :hls_js,
      configuration: %MediaConfiguration{
        container: :mpegts,
        mime: "video/mp2t",
        video: %{
          codec_string: "avc1.42C029",
          width: 1920,
          height: 1080,
          frame_rate: 30.0,
          bit_rate: 8_000_000
        },
        audio: %{codec_string: "mp4a.40.2", sample_rate: 48_000, channels: 2, bit_rate: 128_000}
      }
    }
  end
end
