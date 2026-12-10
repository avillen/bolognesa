defmodule BolognesaWeb.Music.Index.State.Track do
  @moduledoc "Localized music list presentation."
  use Gettext, backend: BolognesaWeb.Gettext
  alias Bolognesa.Music.Domain.ReadModels.TrackRow
  alias BolognesaWeb.DateFormat

  @type t :: %__MODULE__{
          id: pos_integer(),
          track_id: pos_integer() | nil,
          library_id: pos_integer(),
          artist_id: pos_integer() | nil,
          album_id: pos_integer() | nil,
          title: String.t(),
          artist: String.t(),
          album: String.t(),
          duration: String.t(),
          last_played: String.t(),
          last_played_date: String.t() | nil,
          play_count: non_neg_integer(),
          state: atom(),
          state_label: String.t(),
          disc_number: pos_integer() | nil,
          track_number: pos_integer() | nil
        }

  defstruct [
    :id,
    :track_id,
    :library_id,
    :artist_id,
    :album_id,
    :title,
    :artist,
    :album,
    :duration,
    :last_played,
    :last_played_date,
    :play_count,
    :state,
    :state_label,
    :disc_number,
    :track_number
  ]

  @spec from_row(TrackRow.t()) :: t()
  def from_row(track),
    do: %__MODULE__{
      id: track.file_id,
      track_id: track.id,
      library_id: track.library_id,
      artist_id: track.artist_id,
      album_id: track.album_id,
      title: track.title,
      artist: track.artist || gettext("Artista desconocido"),
      album: track.album || gettext("Sin álbum"),
      duration: duration(track.duration_ms),
      last_played: last_played(track.last_played_at, track.play_count),
      last_played_date: track.last_played_at && DateFormat.date(track.last_played_at),
      play_count: track.play_count || 0,
      state: track.state,
      state_label: label(track.state),
      disc_number: track.disc_number,
      track_number: track.track_number
    }

  defp last_played(nil, _count), do: gettext("Nunca reproducida")

  defp last_played(date, count) do
    formatted = DateFormat.date(date)
    text = gettext("Última reproducción: %{date}", date: formatted)

    if count > 0,
      do: text <> " · " <> ngettext("%{count} reproducción", "%{count} reproducciones", count),
      else: text
  end

  defp duration(nil), do: "—"

  defp duration(ms) do
    seconds = div(ms, 1000)

    "#{div(seconds, 60)}:#{seconds |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")}"
  end

  defp label(:ready), do: gettext("Disponible")
  defp label(:pending), do: gettext("Procesando audio")
  defp label(:inspection_failed), do: gettext("Error de análisis de audio")
  defp label(:import_failed), do: gettext("Error al importar la canción")
end
