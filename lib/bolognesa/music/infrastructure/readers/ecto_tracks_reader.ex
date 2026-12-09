defmodule Bolognesa.Music.Infrastructure.Readers.EctoTracksReader do
  @moduledoc false
  @behaviour Bolognesa.Music.Application.Ports.Readers.TracksReader
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema

  alias Bolognesa.Infrastructure.Persistence.MusicAlbumSchema
  alias Bolognesa.Infrastructure.Persistence.MusicArtistSchema
  alias Bolognesa.Infrastructure.Persistence.MusicImportSchema
  alias Bolognesa.Infrastructure.Persistence.MusicListeningActivitySchema
  alias Bolognesa.Infrastructure.Persistence.MusicTrackSchema

  alias Bolognesa.Music.Domain.ReadModels.TrackPage
  alias Bolognesa.Music.Domain.ReadModels.TrackRow
  alias Bolognesa.Music.Domain.ValueObjects.CatalogMetadata
  alias Bolognesa.Music.Domain.ValueObjects.FileTags
  alias Bolognesa.Music.Domain.ValueObjects.Observation
  alias Bolognesa.Music.Infrastructure.Readers.QueryFilters
  alias Bolognesa.Repo

  # Only the columns row/1 and state/4 read; inspection JSON payloads stay unloaded.
  @file_fields [:id, :library_id, :relative_path, :revision]
  @inspection_fields [:id, :token, :observed_revision, :state, :failure_reason, :duration_ms]
  @track_fields [
    :id,
    :title,
    :artist_id,
    :album_id,
    :observed_revision,
    :inspection_token,
    :disc_number,
    :track_number
  ]
  @import_fields [:id, :inspection_token, :state, :failure_reason]

  @impl true
  def fetch_track(track_id) do
    row =
      base_query(nil, 0)
      |> where([_file, _library, _inspection, track], track.id == ^track_id)
      |> limit(1)
      |> Repo.one(log: false)

    case row do
      nil -> {:error, :not_found}
      value -> {:ok, row(value)}
    end
  rescue
    DBConnection.ConnectionError -> {:error, :unavailable}
    Postgrex.Error -> {:error, :unavailable}
  end

  @impl true
  def list_tracks(query, page, library_id, user_id) do
    with :ok <- QueryFilters.library_scope(library_id) do
      base = base_query(library_id, user_id) |> search(query)
      {:ok, read_page(base, page, QueryFilters.page_size(), :title)}
    end
  rescue
    DBConnection.ConnectionError -> {:error, :unavailable}
    Postgrex.Error -> {:error, :unavailable}
  end

  @impl true
  def list_album_tracks(album_id, query, page, library_id, limit, user_id) do
    with :ok <- QueryFilters.library_scope(library_id),
         {:ok, album, artist} <- fetch_album(album_id, library_id) do
      base =
        base_query(library_id, user_id)
        |> where([_file, _library, _inspection, track], track.album_id == ^album_id)
        |> search(query)

      result = read_page(base, page, size(limit), :album)
      total = Repo.aggregate(base, :count, :id, log: false)

      {:ok,
       %{
         result
         | total: total,
           heading: album.title,
           album_artist: artist,
           album_year: album.year
       }}
    end
  rescue
    DBConnection.ConnectionError -> {:error, :unavailable}
    Postgrex.Error -> {:error, :unavailable}
  end

  defp fetch_album(id, library_id) do
    query =
      from album in MusicAlbumSchema,
        left_join: artist in MusicArtistSchema,
        on: artist.id == album.artist_id,
        where: album.id == ^id,
        select: {album, artist.name}

    case Repo.one(query, log: false) do
      {%{library_id: library} = album, artist}
      when is_nil(library_id) or library_id == library ->
        {:ok, album, artist}

      _ ->
        {:error, :not_found}
    end
  end

  defp size(:page), do: QueryFilters.page_size()
  defp size(limit), do: limit

  defp read_page(base, page, size, order) do
    {rows, has_next?} = base |> ordered(order) |> QueryFilters.lookahead_page(page, size)
    %TrackPage{items: Enum.map(rows, &row/1), has_next?: has_next?, page: page, page_size: size}
  end

  defp ordered(query, :album),
    do:
      order_by(query, [file, _library, _inspection, track],
        asc_nulls_last: track.disc_number,
        asc_nulls_last: track.track_number,
        asc: file.relative_path,
        asc: track.id
      )

  defp ordered(query, :title) do
    order_by(query, [file, _library, _inspection, track],
      asc:
        fragment(
          "COALESCE(?, regexp_replace(regexp_replace(encode(?, 'escape'), '^.*/', ''), '(.+)\\.[^.]*$', '\\1'))",
          track.title,
          file.relative_path
        ),
      asc: file.id
    )
  end

  defp base_query(library_id, user_id) do
    query =
      from(file in MediaFileSchema,
        join: library in LibrarySchema,
        on: library.id == file.library_id,
        left_join: inspection in InspectionSchema,
        on: inspection.media_file_id == file.id,
        left_join: track in MusicTrackSchema,
        on: track.media_file_id == file.id,
        left_join: artist in MusicArtistSchema,
        on: artist.id == track.artist_id,
        left_join: album in MusicAlbumSchema,
        on: album.id == track.album_id,
        left_join: import_state in MusicImportSchema,
        on: import_state.media_file_id == file.id,
        left_join: activity in MusicListeningActivitySchema,
        on: activity.track_id == track.id and activity.user_id == ^user_id,
        where: library.content_type == :music and file.availability == :available,
        select:
          {struct(file, @file_fields), struct(inspection, @inspection_fields),
           struct(track, @track_fields), artist.name, album.title,
           struct(import_state, @import_fields), activity.last_played_at,
           coalesce(activity.play_count, 0)}
      )

    if library_id, do: where(query, [file], file.library_id == ^library_id), else: query
  end

  defp search(query, ""), do: query

  defp search(query, text) do
    pattern = QueryFilters.contains_pattern(text)

    where(
      query,
      [file, _library, _inspection, track, artist, album],
      ilike(track.title, ^pattern) or ilike(artist.name, ^pattern) or ilike(album.title, ^pattern) or
        ilike(fragment("encode(?, 'escape')", file.relative_path), ^pattern)
    )
  end

  defp row({file, inspection, track, artist, album, import_state, last_played_at, play_count}) do
    state = state(file, inspection, track, import_state)

    title =
      if track,
        do: track.title,
        else:
          CatalogMetadata.from_observation(%Observation{
            relative_path: file.relative_path,
            music_tags: %FileTags{}
          }).title

    %TrackRow{
      id: track && track.id,
      file_id: file.id,
      library_id: file.library_id,
      artist_id: track && track.artist_id,
      album_id: track && track.album_id,
      title: title,
      artist: artist,
      album: album,
      duration_ms: inspection && inspection.duration_ms,
      state: state,
      failure_reason: failure(state, inspection, import_state),
      disc_number: track && track.disc_number,
      track_number: track && track.track_number,
      last_played_at: last_played_at,
      play_count: play_count
    }
  end

  defp state(_file, nil, _track, _import), do: :pending

  defp state(file, inspection, track, import_state) do
    cond do
      inspection.observed_revision != file.revision -> :pending
      inspection.state == :failed -> :inspection_failed
      inspection.state != :succeeded -> :pending
      true -> imported_state(file, inspection, track, import_state)
    end
  end

  defp imported_state(_file, _inspection, _track, nil), do: :pending

  defp imported_state(file, inspection, track, import_state) do
    cond do
      import_state.inspection_token != inspection.token -> :pending
      import_state.state == :failed -> :import_failed
      import_state.state == :succeeded -> ready_state(file, inspection, track)
      true -> :pending
    end
  end

  defp ready_state(_file, _inspection, nil), do: :pending

  defp ready_state(file, inspection, track) do
    if track.observed_revision == file.revision and track.inspection_token == inspection.token,
      do: :ready,
      else: :pending
  end

  defp failure(:inspection_failed, inspection, _import), do: inspection.failure_reason
  defp failure(:import_failed, _inspection, import_state), do: import_state.failure_reason
  defp failure(_state, _inspection, _import), do: nil
end
