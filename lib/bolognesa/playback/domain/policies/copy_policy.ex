defmodule Bolognesa.Playback.Domain.Policies.CopyPolicy do
  @moduledoc "Decide which source streams can be copied into a converted delivery unchanged."
  alias Bolognesa.Playback.Domain.Policies.SdrPolicy
  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack
  alias Bolognesa.Playback.Domain.ValueObjects.OutputProfile

  @copy_sample_rates [32_000, 44_100, 48_000]
  @copy_aac_profiles ["LC", "HE-AAC"]
  @max_output_frame_rate OutputProfile.max_frame_rate()
  # general_level_idc is 30 x level: HEVC 5.1 covers 2160p up to ~64 fps.
  @max_hevc_copy_level 153
  # ffprobe reports AV1 levels as seq_level_idx: 0 is level 2.0 and 13 is level 5.1.
  @max_av1_copy_level 13
  @av1_formats [{"Main", "yuv420p", 8}, {"Main", "yuv420p10le", 10}]
  @max_uhd_copy_width 3840
  @max_uhd_copy_height 2160

  @doc "Whether the track carries an exact codec string a browser can be asked about."
  @spec exact_codec?(TechnicalTrack.t()) :: boolean()
  def exact_codec?(%TechnicalTrack{codec: "h264", codec_string: value}) when is_binary(value),
    do: Regex.match?(~r/^avc1\.[0-9A-F]{6}$/, value)

  def exact_codec?(%TechnicalTrack{codec: "hevc", codec_string: value}) when is_binary(value),
    do:
      Regex.match?(
        ~r/^(hvc1|hev1)\.[ABC]?[0-9]{1,2}\.[0-9A-F]{1,8}\.[LH][0-9]{1,3}(\.[0-9A-F]{2}){0,6}$/,
        value
      )

  def exact_codec?(%TechnicalTrack{codec: "av1", codec_string: value}) when is_binary(value),
    do: Regex.match?(~r/^av01\.[0-2]\.[0-9]{2}[MH]\.(08|10|12)$/, value)

  def exact_codec?(%TechnicalTrack{codec: "aac", codec_string: "mp4a.40.2"}), do: true
  def exact_codec?(_), do: false

  @doc "Whether the video, with a known size and frame rate, can be copied."
  @spec video?(TechnicalTrack.t()) :: boolean()
  def video?(video), do: video_format?(video) and bit_rate_within_cap?(video)

  # The browser still has to confirm each copied configuration; anything else becomes AAC-LC.
  @doc "Whether the audio can be copied."
  @spec audio?(TechnicalTrack.t()) :: boolean()
  def audio?(%TechnicalTrack{codec: "aac"} = audio),
    do: exact_codec?(audio) and audio.profile in @copy_aac_profiles and audio_layout?(audio)

  def audio?(%TechnicalTrack{codec: "mp3"} = audio), do: audio_layout?(audio)
  def audio?(_), do: false

  defp video_format?(%TechnicalTrack{codec: "h264"} = video) do
    exact_codec?(video) and SdrPolicy.sdr_facts?(video) and video.pixel_format == "yuv420p" and
      video.bit_depth == 8 and video.profile in ["Constrained Baseline", "Main", "High"] and
      video.level in 1..41 and TechnicalTrack.frame_rate(video) <= @max_output_frame_rate and
      video.width <= OutputProfile.max_width() and video.height <= OutputProfile.max_height()
  end

  defp video_format?(%TechnicalTrack{codec: "hevc"} = video) do
    exact_codec?(video) and SdrPolicy.hevc_format?(video) and
      (SdrPolicy.sdr_facts?(video) or SdrPolicy.hdr_facts?(video)) and
      video.level in 1..@max_hevc_copy_level and within_uhd?(video)
  end

  defp video_format?(%TechnicalTrack{codec: "av1"} = video) do
    exact_codec?(video) and
      {video.profile, video.pixel_format, video.bit_depth} in @av1_formats and
      (SdrPolicy.sdr_facts?(video) or SdrPolicy.hdr_facts?(video)) and
      video.level in 0..@max_av1_copy_level and within_uhd?(video)
  end

  defp video_format?(_video), do: false

  defp within_uhd?(video),
    do: video.width <= @max_uhd_copy_width and video.height <= @max_uhd_copy_height

  defp bit_rate_within_cap?(video),
    do: is_nil(video.bit_rate) or video.bit_rate <= OutputProfile.video_bit_rate()

  defp audio_layout?(audio),
    do: audio.channels in [1, 2] and audio.sample_rate in @copy_sample_rates
end
