defmodule Bolognesa.Music.Application.Ports.Readers.TracksReader do
  @moduledoc """
  Bounded, library-scoped local music reads.

  Every `TrackPage` reports `has_next?` from one lookahead row. `list_tracks/4`
  leaves `total` nil (no count); `list_album_tracks/6` keeps the exact album
  `total` for the detail heading and the oversized-queue check. The adapter owns
  the size of a `:page` read and reports the size used in `page_size`.
  """
  alias Bolognesa.Music.Domain.Entities.Album
  alias Bolognesa.Music.Domain.Entities.Track
  alias Bolognesa.Music.Domain.ReadModels.TrackPage
  @type adapter :: atom()
  @callback fetch_track(Track.id()) ::
              {:ok, Bolognesa.Music.Domain.ReadModels.TrackRow.t()}
              | :not_found
              | {:error, :unavailable}
  @callback list_tracks(
              String.t(),
              pos_integer(),
              library_id :: pos_integer() | nil,
              user_id :: pos_integer()
            ) ::
              {:ok, TrackPage.t()} | {:error, :not_found | :unavailable}
  @callback list_album_tracks(
              Album.id(),
              String.t(),
              pos_integer(),
              library_id :: pos_integer() | nil,
              limit :: :page | pos_integer(),
              user_id :: pos_integer()
            ) :: {:ok, TrackPage.t()} | {:error, :not_found | :unavailable}
end
