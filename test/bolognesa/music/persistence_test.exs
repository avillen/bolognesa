defmodule Bolognesa.Music.PersistenceTest do
  alias Bolognesa.MusicFixtures
  use Bolognesa.DataCase, async: true
  import Bolognesa.MusicFixtures

  alias Bolognesa.Infrastructure.Persistence.MusicAlbumSchema
  alias Bolognesa.Infrastructure.Persistence.MusicArtistSchema
  alias Bolognesa.Infrastructure.Persistence.MusicTrackSchema
  alias Bolognesa.Music
  alias Ecto.Changeset

  test "unique file association and bounded numbers" do
    fixture = music_fixture()

    attrs = %{
      media_file_id: fixture.file.id,
      library_id: fixture.library.id,
      title: "Sample",
      observed_revision: 1,
      inspection_token: fixture.inspection.token
    }

    assert {:ok, _track} = Repo.insert(MusicTrackSchema.changeset(%MusicTrackSchema{}, attrs))

    assert {:error, changeset} =
             Repo.insert(MusicTrackSchema.changeset(%MusicTrackSchema{}, attrs))

    assert errors_on(changeset).media_file_id != []

    assert {:error, changeset} =
             Repo.insert(
               MusicTrackSchema.changeset(
                 %MusicTrackSchema{},
                 Map.merge(attrs, %{media_file_id: music_fixture().file.id, track_number: 10_000})
               )
             )

    assert errors_on(changeset).track_number != []
  end

  test "artists and albums without an artist have unique local keys" do
    fixture = music_fixture()
    artist = %{library_id: fixture.library.id, name: "Sample", normalized_name: "sample"}
    assert {:ok, _} = Repo.insert(MusicArtistSchema.changeset(%MusicArtistSchema{}, artist))
    assert {:error, _} = Repo.insert(MusicArtistSchema.changeset(%MusicArtistSchema{}, artist))

    album = %{
      library_id: fixture.library.id,
      source_parent: "album",
      title: "Album",
      normalized_title: "album",
      album_artist_key: ""
    }

    assert {:ok, _} = Repo.insert(MusicAlbumSchema.changeset(%MusicAlbumSchema{}, album))
    assert {:error, _} = Repo.insert(MusicAlbumSchema.changeset(%MusicAlbumSchema{}, album))
  end

  test "inventory cannot be deleted beneath a track" do
    fixture = music_fixture()

    Repo.insert!(
      MusicTrackSchema.changeset(%MusicTrackSchema{}, %{
        media_file_id: fixture.file.id,
        library_id: fixture.library.id,
        title: "Sample",
        observed_revision: 1,
        inspection_token: fixture.inspection.token
      })
    )

    assert_raise Ecto.ConstraintError, fn -> Repo.delete!(fixture.file) end
  end

  describe "disc folders and album cleanup" do
    defp refresh(fixture, path) do
      Repo.update!(Changeset.change(fixture.file, relative_path: path))
      assert :ok = Music.refresh_track(fixture.file.id, fixture.file.revision)
      Repo.get_by!(MusicTrackSchema, media_file_id: fixture.file.id)
    end

    test "discs of one release share an album" do
      tags = %{"album" => "Album", "artist" => "Band"}
      first = music_fixture(relative_path: "Band/Album/CD1/a.mp3", tags: tags)

      second =
        music_fixture(library: first.library, relative_path: "Band/Album/CD2/b.mp3", tags: tags)

      assert :ok = Music.refresh_track(first.file.id, 1)
      assert :ok = Music.refresh_track(second.file.id, 1)

      a = Repo.get_by!(MusicTrackSchema, media_file_id: first.file.id)
      b = Repo.get_by!(MusicTrackSchema, media_file_id: second.file.id)
      assert a.album_id == b.album_id
      assert {a.disc_number, b.disc_number} == {1, 2}
    end

    test "moving a track deletes the emptied album and keeps a shared one" do
      tags = %{"album" => "Album"}
      fixture = music_fixture(relative_path: "one/a.mp3", tags: tags)
      assert :ok = Music.refresh_track(fixture.file.id, 1)
      old = Repo.get_by!(MusicTrackSchema, media_file_id: fixture.file.id).album_id

      moved = refresh(fixture, "two/a.mp3")
      assert moved.album_id != old
      assert Repo.get(MusicAlbumSchema, old) == nil

      Repo.insert!(
        MusicTrackSchema.changeset(%MusicTrackSchema{}, %{
          media_file_id: music_fixture(library: fixture.library).file.id,
          library_id: fixture.library.id,
          title: "Other",
          album_id: moved.album_id,
          observed_revision: 1,
          inspection_token: fixture.inspection.token
        })
      )

      refresh(fixture, "three/a.mp3")
      assert Repo.get(MusicAlbumSchema, moved.album_id)
    end
  end
end
