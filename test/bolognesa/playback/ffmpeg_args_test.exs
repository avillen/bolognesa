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

  test "copied HEVC is tagged hvc1 and published as fMP4 segments" do
    plan = plan(:audio_conversion)
    video = %{plan.configuration.video | codec_string: "hvc1.2.4.L150.B0"}
    configuration = %{plan.configuration | container: :fmp4, mime: "video/mp4", video: video}
    plan = %{plan | configuration: configuration}
    args = FfmpegArgs.for(plan, "/movies/original.mkv", "/tmp/session", 12_000)
    pairs = Enum.chunk_every(args, 2, 1, :discard)

    assert ["-c:v", "copy"] in pairs
    assert ["-tag:v", "hvc1"] in pairs
    assert ["-bsf:v", ~S"noise=drop=if(eq(n\,0)\,st(0\,pts)*0\,lt(pts\,ld(0)))"] in pairs
    assert ["-hls_segment_type", "fmp4"] in pairs
    assert ["-hls_fmp4_init_filename", "init.mp4"] in pairs
    assert ["-hls_segment_filename", "/tmp/session/seg-%06d.m4s"] in pairs
    assert ["-hls_flags", "delete_segments+temp_file"] in pairs
    assert ["-ss", "12.000"] in pairs
    assert ["-hls_segment_options", "movflags=+negative_cts_offsets"] in pairs
    seek_at = Enum.find_index(args, &(&1 == "-noaccurate_seek"))
    assert seek_at && seek_at < Enum.find_index(args, &(&1 == "-i"))
    assert List.last(args) == "/tmp/session/index.m3u8"

    args = FfmpegArgs.for(plan(:remux), "/m.mkv", "/tmp/s", 0)
    refute "-noaccurate_seek" in args
    refute "-hls_segment_options" in args
    pairs = Enum.chunk_every(args, 2, 1, :discard)
    assert ["-hls_segment_type", "mpegts"] in pairs
    assert ["-hls_segment_filename", "/tmp/s/seg-%06d.ts"] in pairs

    assert [
             "-bsf:v",
             ~S"noise=drop=if(eq(n\,0)\,st(0\,pts)*0\,lt(pts\,ld(0))),h264_mp4toannexb"
           ] in pairs
  end

  test "copied AV1 keeps the default av01 tag in fMP4 segments" do
    plan = plan(:audio_conversion)
    video = %{plan.configuration.video | codec_string: "av01.0.12M.10"}
    configuration = %{plan.configuration | container: :fmp4, mime: "video/mp4", video: video}
    plan = %{plan | configuration: configuration}
    args = FfmpegArgs.for(plan, "/movies/original.mkv", "/tmp/session", 12_000)
    pairs = Enum.chunk_every(args, 2, 1, :discard)

    refute "-tag:v" in args
    assert ["-c:v", "copy"] in pairs
    assert ["-bsf:v", ~S"noise=drop=if(eq(n\,0)\,st(0\,pts)*0\,lt(pts\,ld(0)))"] in pairs
    assert ["-hls_segment_type", "fmp4"] in pairs
    assert "-noaccurate_seek" in args
  end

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
