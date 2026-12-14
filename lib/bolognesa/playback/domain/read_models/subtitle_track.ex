defmodule Bolognesa.Playback.Domain.ReadModels.SubtitleTrack do
  @moduledoc """
  An embedded subtitle track offered to the player. Text tracks are offered once their WebVTT
  is extracted; image tracks are listed as unsupported, since they would need burning in.
  """

  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack

  @type t :: %__MODULE__{
          index: non_neg_integer(),
          language: String.t() | nil,
          forced?: boolean(),
          supported?: boolean()
        }

  @enforce_keys [:index, :supported?]
  defstruct [:index, :language, :supported?, forced?: false]

  @image_codecs ["hdmv_pgs_subtitle", "dvd_subtitle", "dvb_subtitle"]

  @doc "The offered tracks in stream order, given the indexes whose WebVTT is extracted."
  @spec offered([TechnicalTrack.t()], [non_neg_integer()]) :: [t()]
  def offered(tracks, extracted) do
    for %TechnicalTrack{kind: :subtitle, index: index} = track <- tracks,
        is_integer(index),
        supported? <- [offered_support(track, extracted)],
        supported? != nil do
      %__MODULE__{
        index: index,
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
