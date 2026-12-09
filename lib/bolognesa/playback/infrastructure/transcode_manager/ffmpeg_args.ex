defmodule Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegArgs do
  @moduledoc "Closed FFmpeg argument list for a short sliding HLS stream."

  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan

  @doc """
  Builds the FFmpeg arguments for a validated plan.

  `:threads` bounds libx264 encoder threads (`0` lets FFmpeg choose) and defaults to the
  configured `:transcode_threads`; copied streams ignore it.
  """
  @spec for(DeliveryPlan.t(), String.t(), String.t(), non_neg_integer(), keyword()) ::
          [String.t()]
  def for(%DeliveryPlan{} = plan, input, directory, offset_ms, opts \\ []) do
    threads =
      Keyword.get_lazy(opts, :threads, fn ->
        Application.fetch_env!(:bolognesa, :transcode_threads)
      end)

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
      seek
    ] ++
      seek_args(plan.configuration.container) ++
      [
        "-re",
        "-readrate_initial_burst",
        "12",
        "-i",
        input,
        "-map",
        "0:#{plan.video_index}"
      ] ++
      audio_map ++
      ["-sn", "-dn"] ++
      planned_video_args(plan, threads) ++
      planned_audio_args(plan.audio_action) ++
      output_args(plan.configuration.container, directory)
  end

  # MSE and hls.js ignore fMP4 edit lists: start both tracks on the same keyframe, with no composition offset.
  defp seek_args(:fmp4), do: ["-noaccurate_seek"]
  defp seek_args(:mpegts), do: []

  defp planned_video_args(
         %DeliveryPlan{video_action: :copy, configuration: %{container: :fmp4}},
         _threads
       ),
       do: ["-c:v", "copy", "-tag:v", "hvc1"]

  defp planned_video_args(%DeliveryPlan{video_action: :copy}, _threads),
    do: ["-c:v", "copy", "-bsf:v", "h264_mp4toannexb"]

  defp planned_video_args(%DeliveryPlan{video_action: :h264, configuration: config}, threads) do
    video = config.video

    encoded_video_args(threads) ++
      [
        "-profile:v",
        "baseline",
        "-level:v",
        "4.1",
        "-maxrate:v",
        "8M",
        "-bufsize:v",
        "16M",
        "-vf",
        "scale=#{video.width}:#{video.height}:flags=fast_bilinear",
        "-r",
        Float.to_string(video.frame_rate)
      ]
  end

  defp planned_audio_args(:copy), do: ["-c:a", "copy"]
  defp planned_audio_args(:absent), do: ["-an"]

  defp planned_audio_args(:aac),
    do: ["-c:a", "aac", "-profile:a", "aac_low", "-b:a", "128k", "-ar", "48000", "-ac", "2"]

  defp output_args(container, directory) do
    ["-f", "hls"] ++
      segment_args(container, directory) ++
      [
        "-hls_time",
        "4",
        "-hls_list_size",
        "12",
        "-hls_delete_threshold",
        "2",
        "-hls_flags",
        "delete_segments+temp_file",
        Path.join(directory, "index.m3u8")
      ]
  end

  # scripts/playback/verify-hevc-fmp4.sh runs these copied-HEVC arguments; keep both in sync.
  defp segment_args(:fmp4, directory),
    do: [
      "-hls_segment_type",
      "fmp4",
      "-hls_segment_options",
      "movflags=+negative_cts_offsets",
      "-hls_fmp4_init_filename",
      "init.mp4",
      "-hls_segment_filename",
      Path.join(directory, "seg-%06d.m4s")
    ]

  defp segment_args(:mpegts, directory),
    do: [
      "-hls_segment_type",
      "mpegts",
      "-hls_segment_filename",
      Path.join(directory, "seg-%06d.ts")
    ]

  defp encoded_video_args(threads),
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
      "expr:gte(t,n_forced*4)"
    ]
end
