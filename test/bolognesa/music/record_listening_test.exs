defmodule Bolognesa.Music.RecordListeningTest do
  use Bolognesa.DataCase, async: true
  import Bolognesa.MusicFixtures
  alias Bolognesa.Infrastructure.Persistence.MusicListeningActivitySchema
  alias Bolognesa.Music

  test "each qualifying playback counts once for the account and track" do
    f = refresh_fixture()
    actor = listening_actor()

    assert :ok = Music.record_listening(actor, f.track.id, f.file.id)
    assert :ok = Music.record_listening(actor, f.track.id, f.file.id)

    activity = Repo.get_by!(MusicListeningActivitySchema, user_id: actor.id, track_id: f.track.id)
    assert activity.play_count == 2
  end

  test "an anonymous listener records nothing" do
    f = refresh_fixture()

    assert {:error, :forbidden} = Music.record_listening(nil, f.track.id, f.file.id)
    assert Repo.all(MusicListeningActivitySchema) == []
  end

  test "a file other than the track's own is not found and records nothing" do
    f = refresh_fixture()
    actor = listening_actor()

    assert {:error, :not_found} = Music.record_listening(actor, f.track.id, f.file.id + 1)
    assert {:error, :not_found} = Music.record_listening(actor, 0, f.file.id)
    assert Repo.all(MusicListeningActivitySchema) == []
  end
end
