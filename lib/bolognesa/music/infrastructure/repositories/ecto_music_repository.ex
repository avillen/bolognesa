defmodule Bolognesa.Music.Infrastructure.Repositories.EctoMusicRepository do
  @moduledoc false
  @behaviour Bolognesa.Music.Application.Ports.Repositories.MusicRepository
  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MusicAlbumSchema
  alias Bolognesa.Infrastructure.Persistence.MusicArtistSchema
  alias Bolognesa.Infrastructure.Persistence.MusicImportSchema
  alias Bolognesa.Infrastructure.Persistence.MusicTrackSchema

  alias Bolognesa.Music.Domain.Policies.Grouping
  alias Bolognesa.Music.Infrastructure.Repositories.EctoMusicRepository.MusicMapper
  alias Bolognesa.Music.Infrastructure.Repositories.ImportLock
  alias Bolognesa.Repo

  @impl true
  def apply_observation(observation, metadata) do
    Availability.run(
      fn ->
        fn -> apply_locked(observation, metadata) end
        |> Repo.transaction()
        |> transaction_result()
      end,
      failures: [:connection, :query, :constraint]
    )
  end

  @spec delete_library!(Bolognesa.Music.transaction_repository(), pos_integer()) :: :ok
  def delete_library!(repo, library_id) do
    files = from(file in MediaFileSchema, where: file.library_id == ^library_id, select: file.id)
    imports = from(row in MusicImportSchema, where: row.media_file_id in subquery(files))

    if repo.exists?(where(imports, [row], row.state in [:pending, :running])),
      do: repo.rollback(:music_refresh_in_progress)

    repo.delete_all(imports, log: false)

    # Plays go with their tracks; albums reference artists.
    for schema <- [MusicTrackSchema, MusicAlbumSchema, MusicArtistSchema] do
      repo.delete_all(from(row in schema, where: row.library_id == ^library_id), log: false)
    end

    :ok
  end

  defp transaction_result({:ok, result}), do: result
  defp transaction_result({:error, _reason}), do: {:error, :unavailable}

  defp apply_locked(observation, metadata) do
    %{file_id: id, revision: revision, library_id: library_id, inspection_token: token} =
      observation

    case ImportLock.lock(id) do
      {:ok, %{revision: ^revision, library_id: ^library_id}, %{token: ^token}, import_state} ->
        persist(observation, metadata, import_state)

      _ ->
        {:ok, :stale}
    end
  end

  defp persist(observation, metadata, import_state) do
    artist_id = artist(observation.library_id, metadata.artist)
    album_artist_id = artist(observation.library_id, metadata.album_artist)
    album_id = album(observation.library_id, metadata, album_artist_id)

    previous_album_id =
      Repo.one(
        from(t in MusicTrackSchema,
          where: t.media_file_id == ^observation.file_id,
          select: t.album_id
        ),
        log: false
      )

    attrs = %{
      media_file_id: observation.file_id,
      library_id: observation.library_id,
      title: metadata.title,
      artist_id: artist_id,
      album_id: album_id,
      disc_number: metadata.disc_number,
      track_number: metadata.track_number,
      year: metadata.year,
      observed_revision: observation.revision,
      inspection_token: observation.inspection_token
    }

    Repo.insert!(MusicTrackSchema.changeset(%MusicTrackSchema{}, attrs),
      on_conflict: {:replace, Map.keys(Map.delete(attrs, :media_file_id)) ++ [:updated_at]},
      conflict_target: [:media_file_id],
      log: false
    )

    delete_orphan_album(previous_album_id, album_id)

    Repo.insert!(
      MusicImportSchema.changeset(%MusicImportSchema{}, %{
        media_file_id: observation.file_id,
        observed_revision: observation.revision,
        inspection_token: observation.inspection_token,
        state: :succeeded,
        job_id: import_state && import_state.job_id,
        failure_reason: nil,
        finished_at: DateTime.utc_now()
      }),
      on_conflict:
        {:replace,
         [
           :observed_revision,
           :inspection_token,
           :state,
           :failure_reason,
           :finished_at,
           :updated_at
         ]},
      conflict_target: [:media_file_id],
      log: false
    )

    {:ok,
     Repo.get_by!(MusicTrackSchema, [media_file_id: observation.file_id], log: false)
     |> MusicMapper.to_track()}
  end

  defp delete_orphan_album(previous, current) when is_nil(previous) or previous == current,
    do: :ok

  defp delete_orphan_album(previous, _current) do
    Repo.delete_all(
      from(a in MusicAlbumSchema,
        where:
          a.id == ^previous and
            not exists(from(t in MusicTrackSchema, where: t.album_id == ^previous)),
        select: 1
      ),
      log: false
    )
  end

  defp artist(_library_id, nil), do: nil

  defp artist(library_id, name) do
    key = Grouping.artist_key(name)

    Repo.insert!(
      MusicArtistSchema.changeset(%MusicArtistSchema{}, %{
        library_id: library_id,
        name: name,
        normalized_name: key
      }),
      on_conflict: :nothing,
      conflict_target: [:library_id, :normalized_name],
      log: false
    )

    Repo.get_by!(MusicArtistSchema, [library_id: library_id, normalized_name: key], log: false).id
  end

  defp album(_library_id, %{album: nil}, _artist_id), do: nil

  defp album(library_id, metadata, artist_id) do
    {_, parent, title_key, artist_key} =
      Grouping.album_key(
        library_id,
        metadata.source_parent,
        metadata.album,
        metadata.album_artist
      )

    attrs = %{
      library_id: library_id,
      source_parent: parent,
      title: metadata.album,
      normalized_title: title_key,
      artist_id: artist_id,
      album_artist_key: artist_key,
      year: metadata.year
    }

    keys = [:library_id, :source_parent, :normalized_title, :album_artist_key]

    Repo.insert!(MusicAlbumSchema.changeset(%MusicAlbumSchema{}, attrs),
      on_conflict: :nothing,
      conflict_target: keys,
      log: false
    )

    Repo.get_by!(MusicAlbumSchema, Map.take(attrs, keys), log: false).id
  end
end
