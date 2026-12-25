defmodule Bolognesa.Playback.Domain.ReadModels.SubtitleTrack do
  @moduledoc """
  A subtitle track offered to the player, embedded in the video or in a sidecar file next to it.
  Text tracks are offered once their WebVTT is extracted; image tracks are listed as
  unsupported, since they would need burning in.
  """

  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack

  @typedoc "The stream index of an embedded track, or a sidecar's ID."
  @type id :: non_neg_integer() | {:sidecar, pos_integer()}

  @type t :: %__MODULE__{
          id: id(),
          language: String.t() | nil,
          forced?: boolean(),
          supported?: boolean()
        }

  @enforce_keys [:id, :supported?]
  defstruct [:id, :language, :supported?, forced?: false]

  @image_codecs ["hdmv_pgs_subtitle", "dvd_subtitle", "dvb_subtitle"]

  @doc "The offered embedded tracks in stream order, given the indexes whose WebVTT is extracted."
  @spec offered([TechnicalTrack.t()], [non_neg_integer()]) :: [t()]
  def offered(tracks, extracted) do
    for %TechnicalTrack{kind: :subtitle, index: index} = track <- tracks,
        is_integer(index),
        supported? <- [offered_support(track, extracted)],
        supported? != nil do
      %__MODULE__{
        id: index,
        language: track.language,
        forced?: track.forced? == true,
        supported?: supported?
      }
    end
  end

  defp offered_support(%{index: index, codec: codec}, extracted) do
    cond do
      index in extracted -> true
      codec in @image_codecs -> false
      true -> nil
    end
  end
end
