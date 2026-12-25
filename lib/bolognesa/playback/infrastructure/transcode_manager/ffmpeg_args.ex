defmodule Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegArgs do
  @moduledoc "Closed FFmpeg argument list for a short sliding HLS stream."

  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan
  alias Bolognesa.Playback.Domain.ValueObjects.OutputProfile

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
      planned_audio_args(plan.audio_action, plan.configuration) ++
      output_args(plan.configuration.container, directory)
  end

  # Leading frames of an open GOP depend on frames before the seek point and browsers fail to decode them:
  # drop any packet that presents before the first (keyframe) one.
  @drop_leading_frames ~S"noise=drop=if(eq(n\,0)\,st(0\,pts)*0\,lt(pts\,ld(0)))"

  # MSE and hls.js ignore fMP4 edit lists: start both tracks on the same keyframe, with no composition offset.
  defp seek_args(:fmp4), do: ["-noaccurate_seek"]
  defp seek_args(:mpegts), do: []

  defp planned_video_args(
         %DeliveryPlan{video_action: :copy, configuration: %{container: :fmp4} = config},
         _threads
       ),
       do: ["-c:v", "copy"] ++ fmp4_tag_args(config.video) ++ ["-bsf:v", @drop_leading_frames]

  defp planned_video_args(%DeliveryPlan{video_action: :copy}, _threads),
    do: ["-c:v", "copy", "-bsf:v", @drop_leading_frames <> ",h264_mp4toannexb"]

  defp planned_video_args(%DeliveryPlan{video_action: :h264, configuration: config}, threads) do
    video = config.video

    encoded_video_args(threads) ++
      [
        "-profile:v",
        OutputProfile.x264_profile(),
        "-level:v",
        OutputProfile.x264_level(),
        "-maxrate:v",
        bit_rate(video.bit_rate),
        "-bufsize:v",
        bit_rate(video.bit_rate * 2),
        "-vf",
        "scale=#{video.width}:#{video.height}:flags=fast_bilinear",
        "-r",
        Float.to_string(video.frame_rate)
      ]
  end

  # HEVC needs the hvc1 sample entry; the default tag for AV1 is already av01.
  defp fmp4_tag_args(%{codec_string: "av01." <> _}), do: []
  defp fmp4_tag_args(%{codec_string: "hvc1." <> _}), do: ["-tag:v", "hvc1"]

  defp planned_audio_args(:copy, _configuration), do: ["-c:a", "copy"]
  defp planned_audio_args(:absent, _configuration), do: ["-an"]

  defp planned_audio_args(:aac, %{audio: audio}) do
    [
      "-c:a",
      "aac",
      "-profile:a",
      "aac_low",
      "-b:a",
      bit_rate(audio.bit_rate),
      "-ar",
      Integer.to_string(audio.sample_rate),
      "-ac",
      Integer.to_string(audio.channels)
    ]
  end

  # FFmpeg accepts the same whole-megabit and kilobit spellings the plan states in bits.
  defp bit_rate(bits) when rem(bits, 1_000_000) == 0, do: "#{div(bits, 1_000_000)}M"
  defp bit_rate(bits), do: "#{div(bits, 1_000)}k"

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
