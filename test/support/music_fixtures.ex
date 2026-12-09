defmodule Bolognesa.MusicFixtures do
  alias Bolognesa.Music
  alias Ecto.UUID
  @moduledoc false
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Libraries.Domain.ValueObjects.Inspection.MusicTags
  alias Bolognesa.Repo
  @spec music_fixture(keyword()) :: map()
  def music_fixture(opts \\ []) do
    library =
      Repo.insert!(
        LibrarySchema.changeset(%LibrarySchema{}, %{
          name: "Sample music",
          path: "/sample-music-#{System.unique_integer([:positive])}",
          content_type: :music
        }),
        log: false
      )

    file =
      Repo.insert!(
        MediaFileSchema.changeset(%MediaFileSchema{}, %{
          library_id: library.id,
          relative_path: Keyword.get(opts, :relative_path, "album/sample.mp3"),
          size_bytes: 10,
          modified_at: ~U[2026-10-03 00:00:00.000000Z],
          availability: Keyword.get(opts, :availability, :available),
          revision: Keyword.get(opts, :revision, 1),
          last_seen_generation: UUID.generate()
        }),
        log: false
      )

    tags = MusicTags.from_raw(Keyword.get(opts, :tags, %{}))

    inspection =
      Repo.insert!(
        InspectionSchema.changeset(%InspectionSchema{}, %{
          media_file_id: file.id,
          token: UUID.generate(),
          observed_revision: file.revision,
          state: Keyword.get(opts, :inspection_state, :succeeded),
          format: "mp3",
          duration_ms: 2500,
          tracks: %{"items" => [%{"kind" => "audio", "codec" => "mp3"}]},
          music_tags: Map.from_struct(tags)
        }),
        log: false
      )

    %{
      actor: %AuthenticatedUser{id: 1, role: :admin},
      library: library,
      file: file,
      inspection: inspection
    }
  end

  @spec refresh_fixture(keyword()) :: map()
  def refresh_fixture(opts \\ []) do
    fixture = music_fixture(opts)
    :ok = Music.refresh_track(fixture.file.id, fixture.file.revision)

    Map.put(
      fixture,
      :track,
      Repo.get_by!(Bolognesa.Infrastructure.Persistence.MusicTrackSchema,
        media_file_id: fixture.file.id
      )
    )
  end

  @spec add_tracks(map(), pos_integer()) :: {non_neg_integer(), nil | [term()]}
  def add_tracks(f, count) do
    file_attrs = Map.from_struct(f.file) |> Map.drop([:id, :__meta__])
    track_attrs = Map.from_struct(f.track) |> Map.drop([:id, :__meta__])

    files =
      for _ <- 1..count,
          do:
            Map.put(
              file_attrs,
              :relative_path,
              "album/song-#{System.unique_integer([:positive])}.mp3"
            )

    {_, inserted} =
      Repo.insert_all(Bolognesa.Infrastructure.Persistence.MediaFileSchema, files,
        returning: [:id],
        log: false
      )

    tracks = Enum.map(inserted, &Map.put(track_attrs, :media_file_id, &1.id))

    Repo.insert_all(Bolognesa.Infrastructure.Persistence.MusicTrackSchema, tracks,
      returning: [:id],
      log: false
    )
  end

  @spec listening_actor(atom()) :: AuthenticatedUser.t()
  def listening_actor(role \\ :admin) do
    user =
      Repo.insert!(%Bolognesa.Infrastructure.Persistence.UserSchema{
        name: "Listener",
        email: "listener-#{System.unique_integer([:positive])}@example.com",
        role: Atom.to_string(role),
        hashed_password: "unused"
      })

    %Bolognesa.Accounts.Domain.Entities.AuthenticatedUser{id: user.id, role: role}
  end

  @spec record_activity(pos_integer(), pos_integer(), DateTime.t()) :: term()
  def record_activity(user_id, track_id, played_at) do
    Repo.query!(
      """
      INSERT INTO music_listening_activity (user_id, track_id, last_played_at)
      VALUES ($1, $2, $3)
      ON CONFLICT (user_id, track_id) DO UPDATE SET last_played_at = EXCLUDED.last_played_at
      """,
      [user_id, track_id, played_at]
    )
  end

  @spec count_queries((-> result)) :: {result, non_neg_integer()} when result: term()
  def count_queries(fun) do
    reference = make_ref()

    :ok =
      :telemetry.attach(
        reference,
        [:bolognesa, :repo, :query],
        fn _event, _measurements, _metadata, {owner, tag} ->
          if self() == owner, do: send(owner, {tag, :query})
        end,
        {self(), reference}
      )

    try do
      result = fun.()
      {result, query_count(reference, 0)}
    after
      :telemetry.detach(reference)
    end
  end

  defp query_count(reference, count) do
    receive do
      {^reference, :query} -> query_count(reference, count + 1)
    after
      0 -> count
    end
  end
end
