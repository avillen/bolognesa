defmodule Bolognesa.Music.RecordListeningTest do
  use Bolognesa.DataCase, async: true
  import Bolognesa.MusicFixtures
  alias Bolognesa.Infrastructure.Persistence.MusicPlaySchema
  alias Bolognesa.Music

  test "each qualifying playback appends one play for the account and track" do
    f = refresh_fixture()
    actor = listening_actor()

    assert :ok = Music.record_listening(actor, f.track.id, f.file.id)
    assert :ok = Music.record_listening(actor, f.track.id, f.file.id)

    assert [first, second] = Repo.all(MusicPlaySchema)
    assert {first.user_id, first.track_id} == {actor.id, f.track.id}
    assert {second.user_id, second.track_id} == {actor.id, f.track.id}

    assert {:ok, %{items: [track]}} = Music.list_tracks(actor, "", 1, f.library.id)
    assert track.play_count == 2
    assert track.last_played_at == Enum.max([first.played_at, second.played_at], DateTime)
  end

  test "an anonymous listener records nothing" do
    f = refresh_fixture()

    assert {:error, :forbidden} = Music.record_listening(nil, f.track.id, f.file.id)
    assert Repo.all(MusicPlaySchema) == []
  end

  test "a file other than the track's own is not found and records nothing" do
    f = refresh_fixture()
    actor = listening_actor()

    assert {:error, :not_found} = Music.record_listening(actor, f.track.id, f.file.id + 1)
    assert {:error, :not_found} = Music.record_listening(actor, 0, f.file.id)
    assert Repo.all(MusicPlaySchema) == []
  end
end
