defmodule Bolognesa.Libraries.Infrastructure.Repositories.EctoLibraryRepository do
  @moduledoc false
  @behaviour Bolognesa.Libraries.Application.Ports.Repositories.LibraryRepository

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.ScanSchema
  alias Bolognesa.Libraries.Infrastructure.Repositories.LibraryMapper
  alias Bolognesa.Libraries.Infrastructure.Repositories.Transaction
  alias Bolognesa.Movies
  alias Bolognesa.Music
  alias Bolognesa.Playback
  alias Bolognesa.Repo
  alias Bolognesa.Series

  @impl true
  def insert(details) do
    Availability.run(fn ->
      %LibrarySchema{}
      |> LibrarySchema.changeset(%{
        name: details.name,
        path: details.path,
        content_type: details.content_type
      })
      |> Repo.insert(log: false)
      |> case do
        {:ok, stored} -> {:ok, LibraryMapper.to_library(stored)}
        {:error, changeset} -> {:error, map_error(changeset)}
      end
    end)
  end

  @impl true
  def list_libraries do
    Availability.run(fn ->
      libraries = Repo.all(from_library_query())
      {:ok, Enum.map(libraries, &LibraryMapper.to_library/1)}
    end)
  end

  @impl true
  def rename(library_id, name) do
    Availability.run(fn ->
      query = from(row in LibrarySchema, where: row.id == ^library_id, select: row)
      changes = [name: name, updated_at: DateTime.utc_now()]

      case Repo.update_all(query, [set: changes], log: false) do
        {1, [stored]} -> {:ok, LibraryMapper.to_library(stored)}
        {0, _} -> {:error, :not_found}
      end
    end)
  end

  @impl true
  def delete(library_id) do
    Transaction.run(fn ->
      # The lock waits for, and then blocks, a scan request inserted for this library.
      locked = from(row in LibrarySchema, where: row.id == ^library_id, lock: "FOR UPDATE")

      case Repo.one(locked, log: false) do
        nil -> {:error, :not_found}
        library -> delete_locked(library)
      end
    end)
  end

  defp delete_locked(library) do
    files = from(file in MediaFileSchema, where: file.library_id == ^library.id)
    file_ids = select(files, [file], file.id)
    scans = from(scan in ScanSchema, where: scan.library_id == ^library.id)

    refuse_if!(
      Repo.exists?(where(scans, [scan], scan.state in [:queued, :running, :retrying])),
      :scan_in_progress
    )

    refuse_if!(
      Repo.exists?(
        from(inspection in InspectionSchema,
          where:
            inspection.media_file_id in subquery(file_ids) and
              inspection.state in [:pending, :running]
        )
      ),
      :inspection_in_progress
    )

    # shortcut: sessions live in memory and no lock holds them until the commit (ADR 0040),
    # track them in the database if a session opening meanwhile ever matters.
    open? = Playback.video_sessions_open?(Repo.all(file_ids, log: false))
    refuse_if!(open?, :playback_in_progress)

    content_owner(library.content_type).delete_library_in_transaction!(Repo, library.id)

    # Inspections go with their files.
    Repo.delete_all(files, log: false)
    Repo.delete_all(scans, log: false)
    Repo.delete_all(from(row in LibrarySchema, where: row.id == ^library.id), log: false)
    :ok
  end

  defp content_owner(:movie), do: Movies
  defp content_owner(:series), do: Series
  defp content_owner(:music), do: Music

  defp refuse_if!(true, reason), do: Repo.rollback(reason)
  defp refuse_if!(false, _reason), do: :ok

  defp from_library_query do
    from library in LibrarySchema, order_by: [asc: library.name, asc: library.id]
  end

  defp map_error(changeset) do
    if Enum.any?(changeset.errors, fn {_field, {_message, opts}} ->
         opts[:constraint] == :unique and opts[:constraint_name] == "libraries_path_index"
       end), do: :duplicate_source, else: :unavailable
  end
end
