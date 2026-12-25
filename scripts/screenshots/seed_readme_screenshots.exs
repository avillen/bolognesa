Code.require_file("../dev/demo_support.exs", __DIR__)

alias Bolognesa.Accounts
alias Bolognesa.Infrastructure.LocalSourcePath

alias Bolognesa.Infrastructure.Persistence.{
  EpisodeSchema,
  SeriesIdentificationEpisodeSchema,
  MovieIdentificationSchema,
  SeriesIdentificationSchema,
  InspectionSchema,
  LibrarySchema,
  MediaFileSchema,
  MovieSchema,
  SeasonSchema,
  SeriesSchema
}

alias Bolognesa.Music
alias Bolognesa.Repo

defmodule ReadmeScreenshotSeed do
  alias Bolognesa.Infrastructure.Persistence.{
    SeriesIdentificationEpisodeSchema,
    MovieIdentificationSchema,
    SeriesIdentificationSchema,
    LibrarySchema,
    MediaFileSchema
  }

  alias Bolognesa.Repo

  def insert_media_file!(library_id, directory, relative_path) do
    physical_path = Path.join(directory, relative_path)
    File.mkdir_p!(Path.dirname(physical_path))

    unless File.exists?(physical_path),
      do: File.write!(physical_path, "synthetic media placeholder")

    fixed_mtime = ~U[2025-01-15 12:00:00.000000Z]
    File.touch!(physical_path, DateTime.to_unix(fixed_mtime))

    Repo.insert!(%MediaFileSchema{
      library_id: library_id,
      relative_path: relative_path,
      size_bytes: File.stat!(physical_path).size,
      modified_at: fixed_mtime,
      availability: :available,
      revision: 1,
      last_seen_generation: Ecto.UUID.generate()
    })
  end

  @doc "Seeds files waiting in the review queue and returns the first one's id."
  def insert_review_files!(library_id, directory, files) do
    [first | _] =
      for {name, reason} <- files do
        file = insert_media_file!(library_id, directory, name)

        insert_identification!(file.id, :unmatched, nil, %{
          needs_review: true,
          failure_reason: reason
        })

        file.id
      end

    first
  end

  @spec write_sample_audio!(String.t()) :: :ok
  def write_sample_audio!(path), do: DemoSupport.write_sine_wav!(path, 220)

  def insert_identification!(media_file_id, state, content_id \\ nil, overrides \\ %{}) do
    file = Repo.get!(MediaFileSchema, media_file_id)
    library = Repo.get!(LibrarySchema, file.library_id)

    attrs = %{
      media_file_id: media_file_id,
      state: state,
      origin: if(state == :automatic, do: :automatic),
      observed_revision: 1,
      token: Ecto.UUID.generate(),
      needs_review: false,
      candidate_data: %{items: []},
      finished_at: if(state == :automatic, do: ~U[2025-01-15 12:00:00.000000Z])
    }

    attrs = Map.merge(attrs, overrides)

    Repo.transaction(fn ->
      case library.content_type do
        :movie ->
          Repo.insert!(struct(MovieIdentificationSchema, Map.put(attrs, :movie_id, content_id)))

        :series ->
          decision = Repo.insert!(struct(SeriesIdentificationSchema, attrs))

          if content_id,
            do:
              Repo.insert!(%SeriesIdentificationEpisodeSchema{
                identification_id: decision.id,
                episode_id: content_id,
                position: 1
              })

          decision
      end
    end)
  end
end

root = System.fetch_env!("BOLOGNESA_LIBRARY_ROOTS") |> String.split(":") |> hd()
movie_directory = Path.join(root, "movies")
series_directory = Path.join(root, "series")
music_directory = Path.join(root, "music")
File.mkdir_p!(movie_directory)
File.mkdir_p!(series_directory)
File.mkdir_p!(music_directory)
{:ok, movie_directory} = LocalSourcePath.canonical_directory(movie_directory)
{:ok, series_directory} = LocalSourcePath.canonical_directory(series_directory)
{:ok, music_directory} = LocalSourcePath.canonical_directory(music_directory)

movie_path = System.fetch_env!("BOLOGNESA_SCREENSHOT_VIDEO")
movie_name = "After the Signal.webm"
File.cp!(movie_path, Path.join(movie_directory, movie_name))

{:ok, actor} =
  Accounts.install_admin(%{
    name: "Demo Administrator",
    email: System.get_env("BOLOGNESA_DEMO_EMAIL", "demo@example.test"),
    password: System.get_env("BOLOGNESA_DEMO_PASSWORD", "demo-password-only-for-screenshots")
  })

movie_library =
  Repo.insert!(%LibrarySchema{
    name: "Movies",
    path: movie_directory,
    content_type: :movie
  })

series_library =
  Repo.insert!(%LibrarySchema{
    name: "Series",
    path: series_directory,
    content_type: :series
  })

movie =
  Repo.insert!(%MovieSchema{
    provider: :tmdb,
    provider_id: 900_001,
    title: "After the Signal",
    original_title: "After the Signal",
    year: 2025,
    overview:
      "When a distant transmission reaches a quiet coastal town, a radio engineer follows its signal and discovers a message meant for someone else.",
    poster_path: "/readme-demo-poster.jpg",
    backdrop_path: "/readme-demo-backdrop.jpg"
  })

movie_file =
  ReadmeScreenshotSeed.insert_media_file!(movie_library.id, movie_directory, movie_name)

ReadmeScreenshotSeed.insert_identification!(movie_file.id, :automatic, movie.id)

movie_review_file =
  ReadmeScreenshotSeed.insert_review_files!(movie_library.id, movie_directory, [
    {"Unidentified film.mkv", "unusable_name"},
    {"Harbour Lights (2019).mkv", "not_found"},
    {"The Long Winter.mkv", "provider_unavailable"}
  ])

series =
  Repo.insert!(%SeriesSchema{
    provider: :tmdb,
    provider_id: 900_002,
    title: "Small Hours",
    year: 2024,
    overview: "Six neighbours share a late-night radio show and the stories that reach it.",
    poster_path: "/readme-demo-poster.jpg",
    backdrop_path: "/readme-demo-backdrop.jpg"
  })

season =
  Repo.insert!(%SeasonSchema{
    provider: :tmdb,
    provider_id: 900_003,
    series_id: series.id,
    number: 1,
    title: "Season 1",
    poster_path: "/readme-demo-poster.jpg"
  })

episode =
  Repo.insert!(%EpisodeSchema{
    provider: :tmdb,
    provider_id: 900_004,
    season_id: season.id,
    number: 1,
    title: "The First Call",
    overview: "A caller asks the hosts to play a song no one has heard in years.",
    air_date: ~D[2024-09-12],
    still_path: "/readme-demo-backdrop.jpg"
  })

episode_path = "Small Hours/Season 1/Small Hours S01E01.webm"
File.mkdir_p!(Path.join(series_directory, "Small Hours/Season 1"))
File.cp!(movie_path, Path.join(series_directory, episode_path))

series_file =
  ReadmeScreenshotSeed.insert_media_file!(series_library.id, series_directory, episode_path)

ReadmeScreenshotSeed.insert_identification!(series_file.id, :automatic, episode.id)

# Only the playback regression needs a continuation target; keep README captures unchanged.
next_episode_id =
  if System.get_env("BOLOGNESA_VERIFY_EPISODE_FULLSCREEN") == "1" do
    next_episode =
      Repo.insert!(%EpisodeSchema{
        provider: :tmdb,
        provider_id: 900_005,
        season_id: season.id,
        number: 2,
        title: "The Second Call"
      })

    next_path = "Small Hours/Season 1/Small Hours S01E02.webm"
    File.cp!(movie_path, Path.join(series_directory, next_path))
    next_file = ReadmeScreenshotSeed.insert_media_file!(series_library.id, series_directory, next_path)
    ReadmeScreenshotSeed.insert_identification!(next_file.id, :automatic, next_episode.id)
    next_episode.id
  end

series_review_file =
  ReadmeScreenshotSeed.insert_review_files!(series_library.id, series_directory, [
    {"Night Shift S01E01.mkv", "no_match"},
    {"Night Shift S01E02.mkv", "ambiguous_series"},
    {"Unidentified episode.mkv", "unusable_name"}
  ])

music_library =
  Repo.insert!(%LibrarySchema{name: "Music", path: music_directory, content_type: :music})

music_tracks =
  for {name, tags} <- [
        {"Sample Ensemble/Night Signals/Northern Lights.wav",
         %{
           "title" => "Northern Lights",
           "artist" => "Sample Ensemble",
           "album" => "Night Signals",
           "track" => "1"
         }},
        {"Sample Ensemble/Night Signals/After Rain.wav",
         %{
           "title" => "After Rain",
           "artist" => "Sample Ensemble",
           "album" => "Night Signals",
           "track" => "2"
         }},
        {"Evening Sketch.wav", %{}}
      ] do
    ReadmeScreenshotSeed.write_sample_audio!(Path.join(music_directory, name))
    file = ReadmeScreenshotSeed.insert_media_file!(music_library.id, music_directory, name)
    tags = Bolognesa.Libraries.Domain.ValueObjects.Inspection.MusicTags.from_raw(tags)

    Repo.insert!(
      %InspectionSchema{
        media_file_id: file.id,
        token: Ecto.UUID.generate(),
        observed_revision: 1,
        state: :succeeded,
        format: "wav",
        duration_ms: 10_000,
        tracks: %{"items" => [%{"kind" => "audio", "codec" => "pcm_s16le"}]},
        music_tags: Map.from_struct(tags)
      },
      log: false
    )

    :ok = Music.refresh_track(file.id, 1)
    Repo.get_by!(Bolognesa.Infrastructure.Persistence.MusicTrackSchema, media_file_id: file.id)
  end

# Fixed activity makes Home captures useful and independent of the current date.
# The persistent-player regression starts unplayed to verify its activity update.
if System.get_env("BOLOGNESA_VERIFY_PERSISTENT_MUSIC") != "1" do
  Repo.query!(
    "INSERT INTO music_plays (user_id, track_id, played_at) VALUES ($1, $2, $3)",
    [actor.id, hd(music_tracks).id, ~U[2026-01-15 12:00:00.000000Z]],
    log: false
  )
end

queue_middle_track =
  if System.get_env("BOLOGNESA_VERIFY_PERSISTENT_MUSIC") == "1" do
    middle_path = "Sample Ensemble/Night Signals/Quiet River.wav"
    ReadmeScreenshotSeed.write_sample_audio!(Path.join(music_directory, middle_path))

    middle_file =
      ReadmeScreenshotSeed.insert_media_file!(music_library.id, music_directory, middle_path)

    middle_tags =
      Bolognesa.Libraries.Domain.ValueObjects.Inspection.MusicTags.from_raw(%{
        "title" => "Quiet River",
        "artist" => "Sample Ensemble",
        "album" => "Night Signals",
        "track" => "3"
      })

    Repo.insert!(
      %InspectionSchema{
        media_file_id: middle_file.id,
        token: Ecto.UUID.generate(),
        observed_revision: 1,
        state: :succeeded,
        format: "wav",
        duration_ms: 10_000,
        tracks: %{"items" => [%{"kind" => "audio", "codec" => "pcm_s16le"}]},
        music_tags: Map.from_struct(middle_tags)
      },
      log: false
    )

    :ok = Music.refresh_track(middle_file.id, 1)

    Repo.get_by!(Bolognesa.Infrastructure.Persistence.MusicTrackSchema,
      media_file_id: middle_file.id
    )
  end

pending_queue_track =
  if System.get_env("BOLOGNESA_VERIFY_PERSISTENT_MUSIC") == "1" do
    pending_path = "Sample Ensemble/Night Signals/Queue Pending.wav"
    ReadmeScreenshotSeed.write_sample_audio!(Path.join(music_directory, pending_path))

    pending_file =
      ReadmeScreenshotSeed.insert_media_file!(music_library.id, music_directory, pending_path)

    inspection_tags =
      Bolognesa.Libraries.Domain.ValueObjects.Inspection.MusicTags.from_raw(%{
        "title" => "Queue Pending",
        "artist" => "Sample Ensemble",
        "album" => "Night Signals",
        "track" => "4"
      })

    Repo.insert!(
      %InspectionSchema{
        media_file_id: pending_file.id,
        token: Ecto.UUID.generate(),
        observed_revision: 1,
        state: :succeeded,
        format: "wav",
        duration_ms: 10_000,
        tracks: %{"items" => [%{"kind" => "audio", "codec" => "pcm_s16le"}]},
        music_tags: Map.from_struct(inspection_tags)
      },
      log: false
    )

    :ok = Music.refresh_track(pending_file.id, 1)
    Repo.update!(Ecto.Changeset.change(pending_file, revision: 2))

    Repo.get_by!(Bolognesa.Infrastructure.Persistence.MusicTrackSchema,
      media_file_id: pending_file.id
    )
  end

System.fetch_env!("BOLOGNESA_SCREENSHOT_IDS")
|> File.write!(
  Jason.encode!(%{
    movie_library: movie_library.id,
    series_library: series_library.id,
    music_library: music_library.id,
    music_track: hd(music_tracks).id,
    music_file: hd(music_tracks).media_file_id,
    music_artist: hd(music_tracks).artist_id,
    music_album: hd(music_tracks).album_id,
    music_second_track: Enum.at(music_tracks, 1).id,
    music_second_file: Enum.at(music_tracks, 1).media_file_id,
    music_middle_track: queue_middle_track && queue_middle_track.id,
    music_pending_track: pending_queue_track && pending_queue_track.id,
    movie: movie.id,
    movie_review_file: movie_review_file,
    series_review_file: series_review_file,
    series: series.id,
    season: season.id,
    episode: episode.id,
    next_episode: next_episode_id
  })
)

IO.puts("Seeded deterministic README screenshot data.")
