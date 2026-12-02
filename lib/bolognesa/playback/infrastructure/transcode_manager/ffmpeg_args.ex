defmodule Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegArgs do
  @moduledoc "Closed FFmpeg argument list for a short sliding HLS stream."

  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.VideoEncoder

  @default_threads 2
  # Key frames every 4 s align with `-hls_time 4`.
  @segment_key_frames "expr:gte(t,n_forced*4)"
  # shortcut: first render node only, configure the device path when multi-GPU hosts appear.
  @vaapi_device "/dev/dri/renderD128"

  @doc """
  Builds the FFmpeg arguments for a validated plan.

  `:threads` bounds libx264 encoder threads (`0` lets FFmpeg choose); copied
  streams ignore it. `:encoder` selects the video encoder backend (`:software`
  by default).
  """
  @spec for(DeliveryPlan.t(), String.t(), String.t(), non_neg_integer(), keyword()) ::
          [String.t()]
  def for(%DeliveryPlan{} = plan, input, directory, offset_ms, opts \\ []) do
    threads = Keyword.get(opts, :threads, @default_threads)
    encoder = Keyword.get(opts, :encoder, :software)
    seek = :erlang.float_to_binary(offset_ms / 1_000, decimals: 3)
    audio_map = if plan.audio_index, do: ["-map", "0:#{plan.audio_index}"], else: []

    [
      "-hide_banner",
      "-nostdin",
      "-nostats",
      "-stats_period",
      "1",
      "-progress",
      "pipe:1",
      "-loglevel",
      "error",
      "-ss",
      seek,
      "-re",
      "-readrate_initial_burst",
      "12"
    ] ++
      device_args(encoder, plan.video_action) ++
      ["-i", input, "-map", "0:#{plan.video_index}"] ++
      audio_map ++
      ["-sn", "-dn"] ++
      planned_video_args(plan, encoder, threads) ++
      planned_audio_args(plan.audio_action) ++ output_args(directory)
  end

  @doc "Arguments for a one-second synthetic encode that proves a backend works on this host."
  @spec probe(VideoEncoder.backend()) :: [String.t()]
  def probe(encoder) do
    ["-hide_banner", "-nostdin", "-nostats", "-loglevel", "error"] ++
      device_args(encoder, :h264) ++
      ["-f", "lavfi", "-i", "testsrc2=size=320x240:rate=30", "-t", "1"] ++
      encoded_video_args(encoder, @default_threads, 320, 240, 30.0) ++ ["-f", "null", "-"]
  end

  defp planned_video_args(%DeliveryPlan{video_action: :copy}, _encoder, _threads),
    do: ["-c:v", "copy", "-bsf:v", "h264_mp4toannexb"]

  defp planned_video_args(
         %DeliveryPlan{video_action: :h264, configuration: config},
         encoder,
         threads
       ) do
    video = config.video
    encoded_video_args(encoder, threads, video.width, video.height, video.frame_rate)
  end

  defp device_args(:vaapi, :h264), do: ["-vaapi_device", @vaapi_device]
  defp device_args(_encoder, _video_action), do: []

  defp planned_audio_args(:copy), do: ["-c:a", "copy"]
  defp planned_audio_args(:absent), do: ["-an"]

  defp planned_audio_args(:aac),
    do: ["-c:a", "aac", "-profile:a", "aac_low", "-b:a", "128k", "-ar", "48000", "-ac", "2"]

  defp output_args(directory) do
    [
      "-f",
      "hls",
      "-hls_segment_type",
      "mpegts",
      "-hls_time",
      "4",
      "-hls_list_size",
      "12",
      "-hls_delete_threshold",
      "2",
      "-hls_flags",
      "delete_segments+temp_file",
      "-hls_segment_filename",
      Path.join(directory, "seg-%06d.ts"),
      Path.join(directory, "index.m3u8")
    ]
  end

  defp encoded_video_args(:software, threads, width, height, frame_rate),
    do: [
      "-c:v",
      "libx264",
      "-preset",
      "ultrafast",
      "-crf",
      "25",
      "-pix_fmt",
      "yuv420p",
      "-threads",
      Integer.to_string(threads),
      "-force_key_frames",
      @segment_key_frames,
      "-profile:v",
      "baseline",
      "-level:v",
      "4.1",
      "-maxrate:v",
      "8M",
      "-bufsize:v",
      "16M",
      "-vf",
      scale(width, height),
      "-r",
      Float.to_string(frame_rate)
    ]

  # Both encoders turn the forced key frames into IDR frames; `-g` only caps the GOP between
  # them (h264_rkmpp otherwise defaults to 12 frames). Main avoids relying on per-driver
  # Constrained Baseline support; `VideoEncoder.h264_profile/1` tells Negotiation.
  defp encoded_video_args(encoder, _threads, width, height, frame_rate)
       when encoder in [:vaapi, :rkmpp] do
    {codec, filter} =
      case encoder do
        :vaapi -> {"h264_vaapi", ["-vf", scale(width, height) <> ",format=nv12,hwupload"]}
        :rkmpp -> {"h264_rkmpp", ["-pix_fmt", "nv12", "-vf", scale(width, height)]}
      end

    ["-c:v", codec, "-profile:v", "main", "-level:v", "4.1"] ++
      ["-b:v", "6M", "-maxrate:v", "8M", "-bufsize:v", "16M", "-g", "120"] ++
      ["-force_key_frames", @segment_key_frames] ++
      filter ++ ["-r", Float.to_string(frame_rate)]
  end

  defp scale(width, height), do: "scale=#{width}:#{height}:flags=fast_bilinear"
end
