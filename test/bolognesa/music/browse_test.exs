defmodule Bolognesa.Music.BrowseTest do
  alias Bolognesa.MusicFixtures
  use Bolognesa.DataCase, async: true
  import Bolognesa.MusicFixtures
  alias Bolognesa.Infrastructure.Persistence.MusicAlbumSchema
  alias Bolognesa.Infrastructure.Persistence.MusicTrackSchema
  alias Bolognesa.Music

  test "album activity is the latest track playback for the authenticated account" do
    f = refresh_fixture(tags: %{"artist" => "Ensemble", "album" => "First"})
    actor = listening_actor()
    other = listening_actor(:member)
    {_, [second, _unplayed]} = add_tracks(f, 2)

    record_activity(actor.id, f.track.id, ~U[2026-10-01 10:00:00.000001Z])
    record_activity(actor.id, second.id, ~U[2026-10-02 10:00:00.123456Z])
    record_activity(other.id, f.track.id, ~U[2026-10-03 10:00:00.000000Z])

    assert {:ok, %{items: [album], has_next?: false, page_size: 50}} =
             Music.browse(actor, :albums, nil, "", 1, f.library.id)

    assert album.last_played_at == ~U[2026-10-02 10:00:00.123456Z]

    record_activity(actor.id, f.track.id, ~U[2026-10-04 10:00:00.000000Z])

    assert {:ok, %{items: [updated]}} =
             Music.browse(actor, :albums, nil, "", 1, f.library.id)

    assert updated.last_played_at == ~U[2026-10-04 10:00:00.000000Z]
  end

  test "albums without playback by the account and artist entries have no activity date" do
    f = refresh_fixture(tags: %{"artist" => "Ensemble", "album" => "First"})
    actor = listening_actor()
    other = listening_actor(:member)

    assert {:ok, %{items: [%{last_played_at: nil}]}} =
             Music.browse(actor, :albums, nil, "", 1, nil)

    record_activity(other.id, f.track.id, ~U[2026-10-03 10:00:00.000000Z])

    assert {:ok, %{items: [album]}} = Music.browse(actor, :albums, nil, "", 1, nil)
    assert album.last_played_at == nil
    assert {:ok, %{items: [own]}} = Music.browse(other, :albums, nil, "", 1, nil)
    assert own.last_played_at == ~U[2026-10-03 10:00:00.000000Z]
    assert {:error, :forbidden} = Music.retry_import(other, f.file.id)

    record_activity(actor.id, f.track.id, ~U[2026-10-04 10:00:00.000000Z])
    assert {:ok, %{items: [artist]}} = Music.browse(actor, :artists, nil, "", 1, nil)
    assert artist.last_played_at == nil
  end

  test "album activity includes tracks beyond a page and temporarily missing tracks" do
    f = refresh_fixture(tags: %{"artist" => "Ensemble", "album" => "First"})
    actor = listening_actor()
    {_, tracks} = add_tracks(f, 50)
    last = List.last(tracks)
    record_activity(actor.id, last.id, ~U[2026-10-05 10:00:00.000000Z])

    track = Repo.get!(Bolognesa.Infrastructure.Persistence.MusicTrackSchema, last.id)
    file = Repo.get!(Bolognesa.Infrastructure.Persistence.MediaFileSchema, track.media_file_id)
    Repo.update!(change(file, availability: :missing))

    assert {:ok, %{items: [album]}} =
             Music.browse(actor, :albums, f.track.artist_id, "First", 1, f.library.id)

    assert album.last_played_at == ~U[2026-10-05 10:00:00.000000Z]
  end

  test "album activity stays within its album and library when browsing all libraries" do
    f = refresh_fixture(tags: %{"artist" => "Ensemble", "album" => "First"})
    actor = listening_actor()
    record_activity(actor.id, f.track.id, ~U[2026-10-01 10:00:00.000000Z])

    {{:ok, %{items: [_]}}, initial_queries} =
      count_queries(fn -> Music.browse(actor, :albums, nil, "", 1, nil) end)

    other = refresh_fixture(tags: %{"artist" => "Ensemble", "album" => "First"})
    record_activity(actor.id, other.track.id, ~U[2026-10-06 10:00:00.000000Z])

    {{:ok, %{items: [_, _] = albums}}, queries} =
      count_queries(fn -> Music.browse(actor, :albums, nil, "", 1, nil) end)

    # One paged read with lookahead; no exact count query.
    assert initial_queries == 1
    assert queries == initial_queries
    dates = Map.new(albums, &{&1.id, &1.last_played_at})
    assert dates[f.track.album_id] == ~U[2026-10-01 10:00:00.000000Z]
    assert dates[other.track.album_id] == ~U[2026-10-06 10:00:00.000000Z]

    assert {:ok, %{items: [album], has_next?: false}} =
             Music.browse(actor, :albums, nil, "", 1, f.library.id)

    assert album.id == f.track.album_id
    assert album.last_played_at == ~U[2026-10-01 10:00:00.000000Z]
  end

  test "artist and album reads are authorized and scoped to their library" do
    f = refresh_fixture(tags: %{"artist" => "Ensemble", "album" => "First"})
    other = refresh_fixture(tags: %{"artist" => "Elsewhere", "album" => "Other"})
    assert {:error, :forbidden} = Music.browse(nil, :artists, nil, "", 1, nil)

    assert {:ok, %{items: [artist]}} =
             Music.browse(f.actor, :artists, nil, "", 1, f.library.id)

    assert artist.id == f.track.artist_id
    assert artist.title == "Ensemble"

    assert {:ok, %{items: [album]}} =
             Music.browse(f.actor, :albums, artist.id, "", 1, f.library.id)

    assert album.id == f.track.album_id
    assert album.title == "First"

    assert {:error, :not_found} =
             Music.browse(f.actor, :albums, other.track.artist_id, "", 1, f.library.id)

    assert {:error, :not_found} = Music.album_queue(f.actor, other.track.album_id, f.library.id)
    assert {:error, :invalid_page} = Music.browse(f.actor, :artists, nil, "", 0, nil)
  end

  test "browsing searches literally and hides orphan identities" do
    f = refresh_fixture(tags: %{"artist" => "100%_Ensemble", "album" => "First"})

    assert {:ok, %{items: [_]}} =
             Music.browse(f.actor, :artists, nil, "%_", 1, f.library.id)

    assert {:ok, %{items: [], has_next?: false}} =
             Music.browse(f.actor, :artists, nil, "missing%", 1, f.library.id)

    assert {:ok, %{items: [_]}} = Music.browse(f.actor, :albums, nil, "First", 1, f.library.id)
    Repo.update!(change(f.file, availability: :missing))
    assert {:ok, %{items: []}} = Music.browse(f.actor, :artists, nil, "", 1, f.library.id)
    assert {:ok, %{items: []}} = Music.browse(f.actor, :albums, nil, "", 1, f.library.id)
  end

  test "artist browsing prefers the album credit and hides unavailable files" do
    f =
      refresh_fixture(
        tags: %{"artist" => "Solo", "album_artist" => "Ensemble", "album" => "First"}
      )

    assert {:ok, %{items: [_] = artists}} =
             Music.browse(f.actor, :artists, nil, "", 1, f.library.id)

    assert Enum.map(artists, & &1.title) == ["Ensemble"]

    assert {:ok, %{items: [album]}} =
             Music.browse(f.actor, :albums, hd(artists).id, "", 1, f.library.id)

    assert album.id == f.track.album_id

    assert {:ok, %{items: [track]}} =
             Music.list_album_tracks(f.actor, album.id, "", 1, f.library.id)

    assert track.artist == "Solo"

    Repo.update!(change(f.file, availability: :missing))

    assert {:ok, %{items: [], has_next?: false}} =
             Music.browse(f.actor, :artists, nil, "", 1, f.library.id)
  end

  test "an artist's albums list the newest year first and undated albums last" do
    f = refresh_fixture(tags: %{"artist" => "Ensemble", "album" => "Middle", "date" => "2001"})
    {_, [newer, undated]} = add_tracks(f, 2)
    move_track_to_album(f, newer.id, "Newer", 2020)
    move_track_to_album(f, undated.id, "Undated", nil)

    assert {:ok, %{items: items}} =
             Music.browse(f.actor, :albums, f.track.artist_id, "", 1, nil)

    assert Enum.map(items, &{&1.title, &1.year}) == [
             {"Newer", 2020},
             {"Middle", 2001},
             {"Undated", nil}
           ]

    assert {:ok, %{items: all}} = Music.browse(f.actor, :albums, nil, "", 1, nil)
    assert Enum.map(all, & &1.title) == ["Middle", "Newer", "Undated"]
  end

  test "tracks without an album remain browsable by their artist" do
    f = refresh_fixture(tags: %{"artist" => "Solo"})

    assert {:ok, %{items: [artist]}} =
             Music.browse(f.actor, :artists, nil, "", 1, f.library.id)

    assert artist.title == "Solo"
  end

  defp move_track_to_album(f, track_id, title, year) do
    album =
      Repo.insert!(
        MusicAlbumSchema.changeset(%MusicAlbumSchema{}, %{
          library_id: f.library.id,
          source_parent: title,
          title: title,
          normalized_title: String.downcase(title),
          artist_id: f.track.artist_id,
          album_artist_key: "ensemble",
          year: year
        }),
        log: false
      )

    Repo.update_all(from(t in MusicTrackSchema, where: t.id == ^track_id),
      set: [album_id: album.id]
    )
  end
end
