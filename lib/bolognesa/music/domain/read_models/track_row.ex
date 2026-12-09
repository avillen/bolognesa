defmodule Bolognesa.Music.Domain.ReadModels.TrackRow do
  @moduledoc "Music list item including processing state."

  alias Bolognesa.Music.Domain.Entities.Track

  @type failure_reason ::
          Bolognesa.Music.Domain.Entities.ImportState.failure_reason()
          | :source_changed
          | :source_inaccessible
          | :unsafe_entry
          | :unreadable
          | :unsupported
          | :timeout
          | :tool_unavailable
          | :invalid_output

  @type t :: %__MODULE__{
          id: Track.id() | nil,
          file_id: pos_integer(),
          library_id: pos_integer(),
          artist_id: pos_integer() | nil,
          album_id: pos_integer() | nil,
          title: String.t(),
          artist: String.t() | nil,
          album: String.t() | nil,
          duration_ms: non_neg_integer() | nil,
          state: :pending | :ready | :inspection_failed | :import_failed,
          failure_reason: failure_reason() | nil,
          disc_number: pos_integer() | nil,
          track_number: pos_integer() | nil,
          last_played_at: DateTime.t() | nil,
          play_count: non_neg_integer()
        }

  defstruct [
    :id,
    :file_id,
    :library_id,
    :artist_id,
    :album_id,
    :title,
    :artist,
    :album,
    :duration_ms,
    :state,
    :failure_reason,
    :disc_number,
    :track_number,
    :last_played_at,
    play_count: 0
  ]
end
