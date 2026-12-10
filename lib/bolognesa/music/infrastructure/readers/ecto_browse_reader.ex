defmodule Bolognesa.Music.Infrastructure.Readers.EctoBrowseReader do
  @moduledoc false
  @behaviour Bolognesa.Music.Application.Ports.Readers.BrowseReader
  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MusicAlbumSchema
  alias Bolognesa.Infrastructure.Persistence.MusicArtistSchema
  alias Bolognesa.Infrastructure.Persistence.MusicPlaySchema
  alias Bolognesa.Infrastructure.Persistence.MusicTrackSchema

  alias Bolognesa.Music.Domain.ReadModels.BrowseItem
  alias Bolognesa.Music.Domain.ReadModels.BrowsePage
  alias Bolognesa.Music.Domain.ReadModels.RecentAlbum
  alias Bolognesa.Music.Infrastructure.Readers.QueryFilters
  alias Bolognesa.Music.Infrastructure.Readers.TrackPlays
  alias Bolognesa.Repo

  @impl true
  def list_recent_albums(library_id, user_id) do
    Availability.run(fn ->
      with :ok <- QueryFilters.library_scope(library_id) do
        recent = recent_albums(library_id, latest_activity(library_id, user_id))

        # The final track is looked up only for the three selected albums.
        query =
          from(recent in subquery(recent),
            as: :recent,
            inner_lateral_join: final in subquery(final_track()),
            on: true,
            order_by: [desc: recent.last_played_at, asc: recent.id],
            select: %{
              id: recent.id,
              title: recent.title,
              artist: recent.artist,
              last_played_at: recent.last_played_at,
              track_id: recent.track_id,
              file_id: recent.file_id,
              track_title: recent.track_title,
              track_available?: recent.track_available?,
              final_track_id: final.id
            }
          )

        {:ok, query |> Repo.all(log: false) |> Enum.map(&struct!(RecentAlbum, &1))}
      end
    end)
  end

  # Candidates come from the account's plays, aggregated per track and scoped before
  # DISTINCT, instead of probing every album.
  defp latest_activity(library_id, user_id) do
    from(track in MusicTrackSchema,
      join: activity in subquery(TrackPlays.query(user_id)),
      on: activity.track_id == track.id,
      join: file in MediaFileSchema,
      on: file.id == track.media_file_id,
      distinct: track.album_id,
      order_by: [desc: activity.last_played_at, asc: track.id],
      select: %{
        album_id: track.album_id,
        track_id: track.id,
        file_id: file.id,
        track_title: track.title,
        track_available?: file.availability == :available,
        last_played_at: activity.last_played_at
      }
    )
    |> scope(library_id)
  end

  # The album collection keeps only albums with an available file before LIMIT.
  defp recent_albums(library_id, latest) do
    albums =
      collection(:albums, nil) |> scope(library_id) |> exclude(:order_by) |> exclude(:select)

    from([album, artist] in albums,
      join: latest in subquery(latest),
      on: latest.album_id == album.id,
      order_by: [desc: latest.last_played_at, asc: album.id],
      limit: 3,
      select: %{
        id: album.id,
        title: album.title,
        artist: artist.name,
        last_played_at: latest.last_played_at,
        track_id: latest.track_id,
        file_id: latest.file_id,
        track_title: latest.track_title,
        track_available?: latest.track_available?
      }
    )
  end

  # The last available track in album queue order, for the album bound as `:recent`.
  defp final_track do
    from(track in MusicTrackSchema,
      join: file in MediaFileSchema,
      on: file.id == track.media_file_id,
      where: track.album_id == parent_as(:recent).id and file.availability == :available,
      order_by: [
        desc_nulls_first: track.disc_number,
        desc_nulls_first: track.track_number,
        desc: file.relative_path,
        desc: track.id
      ],
      limit: 1,
      select: %{id: track.id}
    )
  end

  @impl true
  def browse(kind, artist_id, text, page, library_id, user_id) do
    Availability.run(fn ->
      with :ok <- QueryFilters.library_scope(library_id),
           {:ok, heading} <- artist_heading(artist_id, library_id) do
        {rows, has_next?} =
          collection(kind, artist_id)
          |> scope(library_id)
          |> search(text, kind)
          |> order_by([row], asc: row.id)
          |> with_activity(kind, user_id)
          |> QueryFilters.lookahead_page(page, QueryFilters.page_size())

        items = Enum.map(rows, &struct!(BrowseItem, &1))

        {:ok,
         %BrowsePage{
           items: items,
           has_next?: has_next?,
           page: page,
           page_size: QueryFilters.page_size(),
           heading: heading
         }}
      end
    end)
  end

  defp with_activity(query, :artists, _user_id), do: query

  defp with_activity(query, :albums, user_id) do
    latest =
      from(track in MusicTrackSchema,
        join: play in MusicPlaySchema,
        on: play.track_id == track.id and play.user_id == ^user_id,
        where: track.album_id == parent_as(:album).id,
        select: max(play.played_at)
      )

    select_merge(query, [], %{
      last_played_at: type(fragment("?", subquery(latest)), :utc_datetime_usec)
    })
  end

  defp artist_heading(nil, _library), do: {:ok, nil}

  defp artist_heading(id, library) do
    case Repo.one(scope(from(a in MusicArtistSchema, where: a.id == ^id), library), log: false) do
      nil -> {:error, :not_found}
      artist -> {:ok, artist.name}
    end
  end

  defp collection(:artists, _artist) do
    from(a in MusicArtistSchema,
      as: :artist,
      where:
        exists(
          from(t in MusicTrackSchema,
            join: f in MediaFileSchema,
            on: f.id == t.media_file_id,
            left_join: album in MusicAlbumSchema,
            on: album.id == t.album_id,
            where:
              f.availability == :available and
                is_nil(album.artist_id) and t.artist_id == parent_as(:artist).id,
            select: 1
          )
        ) or
          exists(
            from(album in MusicAlbumSchema,
              join: t in MusicTrackSchema,
              on: t.album_id == album.id,
              join: f in MediaFileSchema,
              on: f.id == t.media_file_id,
              where:
                f.availability == :available and
                  album.artist_id == parent_as(:artist).id,
              select: 1
            )
          ),
      order_by: [asc: a.normalized_name],
      select: %{id: a.id, title: a.name, subtitle: nil, year: nil}
    )
  end

  defp collection(:albums, artist_id) do
    query =
      from(a in MusicAlbumSchema,
        as: :album,
        left_join: artist in MusicArtistSchema,
        on: artist.id == a.artist_id,
        where:
          exists(
            from(t in MusicTrackSchema,
              join: f in MediaFileSchema,
              on: f.id == t.media_file_id,
              where: t.album_id == parent_as(:album).id and f.availability == :available,
              select: 1
            )
          ),
        select: %{id: a.id, title: a.title, subtitle: artist.name, year: a.year}
      )

    query
    |> filter_artist(artist_id)
    |> order_albums(artist_id)
  end

  # An artist's albums go newest first, undated ones last; the general list stays alphabetical.
  defp order_albums(query, nil), do: order_by(query, [a], asc: a.normalized_title)

  defp order_albums(query, _artist_id),
    do: order_by(query, [a], desc_nulls_last: a.year, asc: a.normalized_title)

  defp filter_artist(query, nil), do: query

  defp filter_artist(query, id) do
    where(
      query,
      [a],
      a.artist_id == ^id or
        exists(
          from(t in MusicTrackSchema,
            join: f in MediaFileSchema,
            on: f.id == t.media_file_id,
            where:
              t.album_id == parent_as(:album).id and t.artist_id == ^id and
                f.availability == :available,
            select: 1
          )
        )
    )
  end

  defp scope(query, nil), do: query
  defp scope(query, library), do: where(query, [row], row.library_id == ^library)
  defp search(query, "", _kind), do: query

  defp search(query, text, kind),
    do: search_pattern(query, kind, QueryFilters.contains_pattern(text))

  defp search_pattern(query, :artists, pattern),
    do: where(query, [row], ilike(row.name, ^pattern))

  defp search_pattern(query, :albums, pattern),
    do: where(query, [row, artist], ilike(row.title, ^pattern) or ilike(artist.name, ^pattern))
end
