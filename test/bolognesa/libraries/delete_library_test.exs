defmodule Bolognesa.Libraries.DeleteLibraryTest do
  # The transcode session registry is global.
  use Bolognesa.DataCase, async: false

  import Bolognesa.TranscodeFixtures

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.Persistence.EpisodeSchema
  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MovieIdentificationSchema
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Infrastructure.Persistence.MovieWatchedSchema
  alias Bolognesa.Infrastructure.Persistence.MusicAlbumSchema
  alias Bolognesa.Infrastructure.Persistence.MusicArtistSchema
  alias Bolognesa.Infrastructure.Persistence.MusicImportSchema
  alias Bolognesa.Infrastructure.Persistence.MusicPlaySchema
  alias Bolognesa.Infrastructure.Persistence.MusicTrackSchema
  alias Bolognesa.Infrastructure.Persistence.ScanSchema
  alias Bolognesa.Infrastructure.Persistence.SeasonSchema
  alias Bolognesa.Infrastructure.Persistence.SeriesSchema
  alias Bolognesa.Infrastructure.Persistence.SeriesWatchedEntrySchema
  alias Bolognesa.Libraries
  alias Bolognesa.MovieIdentificationFixtures
  alias Bolognesa.MusicFixtures
  alias Bolognesa.Playback.Infrastructure.TranscodeManager
  alias Bolognesa.SeriesFixtures
  alias Ecto.UUID

  @admin %AuthenticatedUser{id: 1, name: "Ada", email: "ada@example.com", role: :admin}
  @member %AuthenticatedUser{id: 2, name: "Joe", email: "joe@example.com", role: :member}

  test "a member cannot delete a library" do
    library = SeriesFixtures.library(:movie)

    assert {:error, :forbidden} = Libraries.delete_library(@member, library.id)
    assert Repo.get(LibrarySchema, library.id)
  end

  test "an unknown library is not found" do
    assert {:error, :not_found} = Libraries.delete_library(@admin, 999_999_999)
  end

  test "deletes the library with its files and scans and notifies the status screen" do
    library = SeriesFixtures.library(:movie)
    file = SeriesFixtures.file(library.id, "Film (2001).mkv")
    insert_inspection!(file, :succeeded)
    {:ok, scan} = Libraries.start_scan(@admin, library.id)
    Repo.update_all(from(row in ScanSchema, where: row.id == ^scan.id), set: [state: :completed])
    :ok = Libraries.subscribe_status_updates(@admin)
    library_id = library.id

    assert :ok = Libraries.delete_library(@admin, library.id)

    assert_receive {:library_status_changed, ^library_id}
    refute Repo.get(LibrarySchema, library.id)
    refute Repo.exists?(from(row in MediaFileSchema, where: row.library_id == ^library.id))
    refute Repo.exists?(from(row in ScanSchema, where: row.library_id == ^library.id))
    refute Repo.exists?(from(row in InspectionSchema, where: row.media_file_id == ^file.id))
  end

  test "deletes an orphaned movie with its watched history and keeps a shared one whole" do
    user = MusicFixtures.listening_actor()
    deleted = SeriesFixtures.library(:movie)
    kept = SeriesFixtures.library(:movie)
    orphan = Repo.insert!(%MovieSchema{provider_id: 101, title: "Only here"})
    shared = Repo.insert!(%MovieSchema{provider_id: 102, title: "Also elsewhere"})
    identify_movie!(SeriesFixtures.file(deleted.id, "Only here.mkv"), orphan)
    identify_movie!(SeriesFixtures.file(deleted.id, "Also elsewhere.mkv"), shared)
    elsewhere = SeriesFixtures.file(kept.id, "Also elsewhere.mkv")
    identify_movie!(elsewhere, shared)

    for movie <- [orphan, shared] do
      Repo.insert!(%MovieWatchedSchema{
        user_id: user.id,
        movie_id: movie.id,
        last_watched_at: DateTime.utc_now()
      })
    end

    assert :ok = Libraries.delete_library(@admin, deleted.id)

    refute Repo.get(MovieSchema, orphan.id)
    refute Repo.exists?(from(row in MovieWatchedSchema, where: row.movie_id == ^orphan.id))
    assert Repo.get(MovieSchema, shared.id)
    assert Repo.get_by(MovieWatchedSchema, user_id: user.id, movie_id: shared.id)

    assert Repo.get_by!(MovieIdentificationSchema, media_file_id: elsewhere.id).movie_id ==
             shared.id
  end

  test "deletes an orphaned series with its watched history and keeps a shared one whole" do
    user = MusicFixtures.listening_actor()
    deleted = SeriesFixtures.library()
    kept = SeriesFixtures.library()
    SeriesFixtures.identify(SeriesFixtures.file(deleted.id, "Only here 1x01.mkv"), 1, [1], 301)
    SeriesFixtures.identify(SeriesFixtures.file(deleted.id, "Shared 1x01.mkv"), 1, [1], 302)
    SeriesFixtures.identify(SeriesFixtures.file(kept.id, "Shared 1x02.mkv"), 1, [2], 302)
    orphan = Repo.get_by!(SeriesSchema, provider_id: 301)
    shared = Repo.get_by!(SeriesSchema, provider_id: 302)
    shared_episodes = episode_ids(shared.id)

    for episode_id <- episode_ids(orphan.id) ++ shared_episodes do
      Repo.insert!(%SeriesWatchedEntrySchema{
        user_id: user.id,
        episode_id: episode_id,
        last_watched_at: DateTime.utc_now()
      })
    end

    assert :ok = Libraries.delete_library(@admin, deleted.id)

    refute Repo.get(SeriesSchema, orphan.id)
    refute Repo.exists?(from(row in SeasonSchema, where: row.series_id == ^orphan.id))
    assert Repo.get(SeriesSchema, shared.id)
    assert Enum.sort(episode_ids(shared.id)) == Enum.sort(shared_episodes)

    watched = from(row in SeriesWatchedEntrySchema, where: row.user_id == ^user.id)
    assert Repo.aggregate(watched, :count) == length(shared_episodes)
  end

  test "deletes the library's music with its plays and keeps another library's music" do
    user = MusicFixtures.listening_actor()
    tags = %{"artist" => "Ensemble", "album" => "First", "title" => "Song"}
    deleted = MusicFixtures.refresh_fixture(tags: tags)
    kept = MusicFixtures.refresh_fixture(tags: tags)
    MusicFixtures.record_activity(user.id, deleted.track.id, DateTime.utc_now())
    MusicFixtures.record_activity(user.id, kept.track.id, DateTime.utc_now())

    assert :ok = Libraries.delete_library(@admin, deleted.library.id)

    for schema <- [MusicTrackSchema, MusicAlbumSchema, MusicArtistSchema] do
      refute Repo.exists?(from(row in schema, where: row.library_id == ^deleted.library.id))
      assert Repo.exists?(from(row in schema, where: row.library_id == ^kept.library.id))
    end

    refute Repo.get_by(MusicImportSchema, media_file_id: deleted.file.id)
    refute Repo.exists?(from(row in MusicPlaySchema, where: row.track_id == ^deleted.track.id))
    assert Repo.exists?(from(row in MusicPlaySchema, where: row.track_id == ^kept.track.id))
  end

  test "a scan in progress refuses the deletion and deletes nothing" do
    library = SeriesFixtures.library(:movie)
    file = SeriesFixtures.file(library.id, "Film.mkv")
    {:ok, _scan} = Libraries.start_scan(@admin, library.id)

    assert {:error, :scan_in_progress} = Libraries.delete_library(@admin, library.id)
    assert Repo.get(LibrarySchema, library.id)
    assert Repo.get(MediaFileSchema, file.id)
  end

  test "pending inspection, identification and music refresh refuse the deletion" do
    inspected = SeriesFixtures.library(:movie)
    insert_inspection!(SeriesFixtures.file(inspected.id, "Film.mkv"), :pending)
    assert {:error, :inspection_in_progress} = Libraries.delete_library(@admin, inspected.id)

    identified = SeriesFixtures.library(:movie)
    pending = SeriesFixtures.file(identified.id, "Film.mkv")

    MovieIdentificationFixtures.insert_decision!(
      %{media_file_id: pending.id, observed_revision: 1, token: UUID.generate(), state: :pending},
      nil
    )

    assert {:error, :identification_in_progress} =
             Libraries.delete_library(@admin, identified.id)

    music = MusicFixtures.refresh_fixture()

    import_row = from(row in MusicImportSchema, where: row.media_file_id == ^music.file.id)
    Repo.update_all(import_row, set: [state: :running])

    assert {:error, :music_refresh_in_progress} =
             Libraries.delete_library(@admin, music.library.id)

    assert Repo.get(MusicTrackSchema, music.track.id)
  end

  test "an open transcode session on one of its files refuses the deletion" do
    %{source: source} = transcode_source(%{})
    library = SeriesFixtures.library(:movie)
    file = SeriesFixtures.file(library.id, "Film.mkv")

    {:ok, session} =
      TranscodeManager.start(1, {:movie, 2}, file.id, source, plan(source, :remux), 0)

    assert {:error, :playback_in_progress} = Libraries.delete_library(@admin, library.id)
    assert Repo.get(MediaFileSchema, file.id)

    :ok = TranscodeManager.stop(session.id)
    assert :ok = Libraries.delete_library(@admin, library.id)
  end

  defp identify_movie!(file, movie) do
    MovieIdentificationFixtures.insert_decision!(
      %{
        media_file_id: file.id,
        observed_revision: 1,
        token: UUID.generate(),
        state: :manual,
        origin: :manual
      },
      movie.id
    )
  end

  defp insert_inspection!(file, state) do
    Repo.insert!(
      InspectionSchema.changeset(%InspectionSchema{}, %{
        media_file_id: file.id,
        token: UUID.generate(),
        observed_revision: file.revision,
        state: state
      })
    )
  end

  defp episode_ids(series_id) do
    Repo.all(
      from(episode in EpisodeSchema,
        join: season in SeasonSchema,
        on: season.id == episode.season_id,
        where: season.series_id == ^series_id,
        select: episode.id
      )
    )
  end
end
