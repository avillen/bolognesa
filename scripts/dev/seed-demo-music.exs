alias Bolognesa.Infrastructure.Persistence.{
  InspectionSchema,
  LibrarySchema,
  MediaFileSchema,
  MusicTrackSchema,
  UserSchema
}

alias Bolognesa.Libraries.Domain.ValueObjects.Inspection.MusicTags
alias Bolognesa.{Music, Repo}

Code.require_file("demo_support.exs", __DIR__)
DemoSupport.require_demo_database!()

root = System.fetch_env!("BOLOGNESA_LIBRARY_ROOTS")
ids = root |> Path.join("sample-ids.json") |> File.read!() |> Jason.decode!()
library = Repo.get!(LibrarySchema, ids["music_library"])
admin = Repo.get_by!(UserSchema, role: "admin")

albums = [
  {"Harbor Lights", "Blue Hour", ["First Light", "Open Water", "Homeward"], 1},
  {"Harbor Lights", "Coastal Roads", ["Mile Zero", "Headlands", "Last Ferry"], 3},
  {"The Paper Planets", "Little Orbits", ["Satellite", "Circles", "Morning Sky"], 2},
  {"The Paper Planets", "Field Notes", ["Wildflowers", "Low Clouds", "Silver Path"], nil},
  {"Glass Garden", "Still Life", ["Glasshouse", "Small Wonders", "Evening Air"], nil}
]

for {{artist, album, titles, heard_track}, album_index} <- Enum.with_index(albums) do
  for {title, index} <- Enum.with_index(titles, 1) do
    relative = Path.join(["Demo Collection", artist, album, "#{index} - #{title}.wav"])

    unless Repo.get_by(MediaFileSchema, library_id: library.id, relative_path: relative) do
      path = Path.join(library.path, relative)
      File.mkdir_p!(Path.dirname(path))

      if File.exists?(path),
        do: raise("Demo music path already exists; leaving it unchanged: #{path}")

      DemoSupport.write_sine_wav!(path, 220 + album_index * 40)

      mtime = ~U[2025-01-15 12:00:00.000000Z]
      File.touch!(path, DateTime.to_unix(mtime))

      file =
        Repo.insert!(%MediaFileSchema{
          library_id: library.id,
          relative_path: relative,
          size_bytes: File.stat!(path).size,
          modified_at: mtime,
          availability: :available,
          revision: 1,
          last_seen_generation: Ecto.UUID.generate()
        })

      tags =
        MusicTags.from_raw(%{
          "title" => title,
          "artist" => artist,
          "album" => album,
          "track" => Integer.to_string(index)
        })

      Repo.insert!(%InspectionSchema{
        media_file_id: file.id,
        token: Ecto.UUID.generate(),
        observed_revision: 1,
        state: :succeeded,
        format: "wav",
        duration_ms: 10_000,
        tracks: %{"items" => [%{"kind" => "audio", "codec" => "pcm_s16le"}]},
        music_tags: Map.from_struct(tags)
      })

      :ok = Music.refresh_track(file.id, 1)

      if index == heard_track do
        track = Repo.get_by!(MusicTrackSchema, media_file_id: file.id)
        date = DateTime.add(DateTime.utc_now(), -album_index * 86_400, :second)

        Repo.query!(
          "INSERT INTO music_listening_activity (user_id, track_id, last_played_at) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING",
          [admin.id, track.id, date], log: false)
      end
    end
  end
end

IO.puts("Demo music is ready; existing tracks and activity were left unchanged.")
