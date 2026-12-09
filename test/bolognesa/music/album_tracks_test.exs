defmodule Bolognesa.Music.AlbumTracksTest do
  use Bolognesa.DataCase, async: true
  import Bolognesa.MusicFixtures
  alias Bolognesa.Music
  alias Bolognesa.Music.Application.UseCases.AlbumTracks
  alias Bolognesa.Music.StaleCountTracksReader

  test "album queue follows disc, track, path and ID with missing numbers last" do
    f =
      refresh_fixture(
        tags: %{"artist" => "Ensemble", "album" => "First", "disc" => "1", "track" => "2"}
      )

    second =
      music_fixture(
        relative_path: "album/a.mp3",
        tags: %{"artist" => "Ensemble", "album" => "First", "disc" => "1", "track" => "1"}
      )

    Repo.update!(change(second.file, library_id: f.library.id))
    :ok = Music.refresh_track(second.file.id, 1)

    missing =
      music_fixture(
        relative_path: "album/z.mp3",
        tags: %{"artist" => "Ensemble", "album" => "First"}
      )

    Repo.update!(change(missing.file, library_id: f.library.id))
    :ok = Music.refresh_track(missing.file.id, 1)
    assert {:ok, tracks} = Music.album_queue(f.actor, f.track.album_id, f.library.id)
    assert Enum.map(tracks, & &1.file_id) == [second.file.id, f.file.id, missing.file.id]
    Repo.update!(change(second.file, revision: 2))
    assert {:ok, [first, _, _]} = Music.album_queue(f.actor, f.track.album_id, f.library.id)
    assert first.state == :pending

    assert {:ok, %{items: items}} =
             Music.list_album_tracks(f.actor, f.track.album_id, "", 1, f.library.id)

    assert Enum.map(items, & &1.file_id) == [second.file.id, f.file.id, missing.file.id]
  end

  test "album playback spans list pages and refuses oversized queues" do
    f = refresh_fixture(tags: %{"artist" => "Ensemble", "album" => "First"})
    add_tracks(f, 50)

    assert {:ok, %{items: page, total: 51, has_next?: true, page_size: 50}} =
             Music.list_album_tracks(f.actor, f.track.album_id, "", 1, f.library.id)

    assert length(page) == 50
    assert {:ok, tracks} = Music.album_queue(f.actor, f.track.album_id, f.library.id)
    assert length(tracks) == 51
    add_tracks(f, 450)
    assert {:error, :album_too_large} = Music.album_queue(f.actor, f.track.album_id, f.library.id)
    assert {:error, :forbidden} = Music.album_queue(nil, f.track.album_id, f.library.id)
  end

  test "a count becoming stale during import cannot admit an oversized queue" do
    actor = %Bolognesa.Accounts.Domain.Entities.AuthenticatedUser{id: 1, role: :admin}

    assert {:error, :album_too_large} =
             AlbumTracks.queue(
               actor,
               1,
               nil,
               StaleCountTracksReader
             )
  end
end
