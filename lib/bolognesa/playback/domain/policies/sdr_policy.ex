defmodule Bolognesa.Playback.Domain.Policies.SdrPolicy do
  @moduledoc "Decide from a video track's color facts whether it is SDR and safe to convert."
  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack

  # HDR needs at least 10-bit samples, so 8-bit 4:2:0 video in these codecs is SDR by
  # construction even when it declares no color facts.
  @legacy_sdr_codecs ~w(mpeg4 msmpeg4v1 msmpeg4v2 msmpeg4v3 mpeg1video mpeg2video h263 flv1 wmv1 wmv2 wmv3 vc1)
  @sdr_transfers [nil, "bt709", "smpte170m", "bt470m", "bt470bg", "iec61966-2-1"]
  @sdr_primaries [nil, "bt709", "smpte170m", "bt470bg", "bt470m"]
  @sdr_matrices [nil, "bt709", "smpte170m", "bt470bg", "fcc"]
  @hdr_transfers ["smpte2084", "arib-std-b67"]
  @hevc_formats [{"Main", "yuv420p", 8}, {"Main 10", "yuv420p10le", 10}]

  @doc "Whether the video can be encoded as SDR: known SDR facts, or SDR by construction."
  @spec safe?(TechnicalTrack.t()) :: boolean()
  def safe?(video), do: known_color_facts?(video) or implied_sdr?(video)

  @doc "Whether every declared color fact is SDR. Absent declarations pass, so copy preserves them."
  @spec sdr_facts?(TechnicalTrack.t()) :: boolean()
  def sdr_facts?(video) do
    video.color_transfer in @sdr_transfers and video.color_primaries in @sdr_primaries and
      video.color_space in @sdr_matrices
  end

  @doc "Whether the track is HEVC Main 8-bit or Main 10 in the pixel formats Bolognesa serves."
  @spec hevc_format?(TechnicalTrack.t()) :: boolean()
  def hevc_format?(video),
    do: {video.profile, video.pixel_format, video.bit_depth} in @hevc_formats

  @doc "Whether the track is Main 10 with fully declared HDR10 or HLG color facts."
  @spec hdr_facts?(TechnicalTrack.t()) :: boolean()
  def hdr_facts?(video) do
    hevc_format?(video) and video.bit_depth == 10 and video.color_transfer in @hdr_transfers and
      video.color_primaries == "bt2020" and video.color_space == "bt2020nc"
  end

  defp known_color_facts?(video) do
    video.profile != nil and video.pixel_format != nil and video.bit_depth in 8..16 and
      video.color_transfer != nil and video.color_primaries != nil and video.color_space != nil and
      sdr_facts?(video)
  end

  # Present declarations must still be SDR-safe; absent ones are SDR by construction here.
  defp implied_sdr?(video) do
    sdr_facts?(video) and (implied_sdr_8bit?(video) or untagged_hevc?(video))
  end

  defp implied_sdr_8bit?(video) do
    video.pixel_format == "yuv420p" and video.bit_depth == 8 and
      (video.codec in @legacy_sdr_codecs or (video.codec == "h264" and video.profile != nil))
  end

  # HDR10 and HLG declare smpte2084/arib-std-b67 and are 10-bit, so untagged HEVC is treated as SDR.
  defp untagged_hevc?(video), do: video.codec == "hevc" and hevc_format?(video)
end
