defmodule Bolognesa.Libraries.Infrastructure.Repositories.EctoInspectionRepository do
  alias Bolognesa.Music
  @moduledoc false
  @behaviour Bolognesa.Libraries.Application.Ports.Repositories.InspectionRepository

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Libraries.Domain.Entities.Inspection
  alias Bolognesa.Libraries.Domain.ReadModels.Scans.InspectionCounts

  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoInspectionRepository.InspectionRequestWriter

  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoInspectionRepository.ObanJobRecovery
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoSubtitleRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.LibraryMapper
  alias Bolognesa.Libraries.Infrastructure.Repositories.MediaFileMapper
  alias Bolognesa.Libraries.Infrastructure.Repositories.Transaction
  alias Bolognesa.Repo

  @spec enqueue_in_transaction!(MediaFileSchema.t(), InspectionSchema.t() | nil) ::
          InspectionSchema.t()
  def enqueue_in_transaction!(file, inspection),
    do: InspectionRequestWriter.enqueue!(file, inspection)

  @impl true
  def request_refresh(file_id, expected_revision, now) do
    transaction(fn ->
      with {:ok, file} <- refresh_file(file_id, expected_revision) do
        inspection =
          Repo.one(
            from row in InspectionSchema, where: row.media_file_id == ^file.id, lock: "FOR UPDATE"
          )

        refresh_current(file, inspection, now)
      end
    end)
  end

  defp refresh_file(file_id, expected_revision) do
    file = Repo.one(from row in MediaFileSchema, where: row.id == ^file_id, lock: "FOR UPDATE")

    case file do
      nil ->
        {:error, :not_found}

      file ->
        validate_refresh_file(file, Repo.get!(LibrarySchema, file.library_id), expected_revision)
    end
  end

  defp validate_refresh_file(_file, %{content_type: :music}, _revision), do: {:error, :not_found}

  defp validate_refresh_file(%{availability: :missing}, _library, _revision),
    do: {:error, :missing}

  defp validate_refresh_file(%{revision: revision}, _library, expected) when revision != expected,
    do: {:error, :source_changed}

  defp validate_refresh_file(file, _library, _revision), do: {:ok, file}

  defp refresh_current(file, %{state: state, observed_revision: revision}, _now)
       when state in [:pending, :running] and revision == file.revision,
       do: {:ok, :already_pending}

  defp refresh_current(file, inspection, now) do
    if refresh_limited?(inspection, now) do
      {:error, :refresh_limited}
    else
      InspectionRequestWriter.enqueue!(file, inspection)
      {:ok, :enqueued}
    end
  end

  defp refresh_limited?(nil, _now), do: false

  defp refresh_limited?(%{state: state, updated_at: updated_at}, now),
    do: Inspection.refresh_limited?(state, updated_at, now)

  @impl true
  def counts_by_library(library_ids) do
    Availability.run(fn ->
      rows =
        Repo.all(
          from file in MediaFileSchema,
            left_join: inspection in InspectionSchema,
            on: inspection.media_file_id == file.id,
            where: file.library_id in ^library_ids and file.availability == :available,
            group_by: [file.library_id, inspection.state, inspection.failure_reason],
            select: {file.library_id, inspection.state, inspection.failure_reason, count(file.id)}
        )

      empty = Map.new(library_ids, &{&1, %InspectionCounts{}})

      {:ok,
       Enum.reduce(rows, empty, fn {library_id, state, reason, count}, counts ->
         Map.update!(counts, library_id, &add_inspection_count({state, reason, count}, &1))
       end)}
    end)
  end

  defp add_inspection_count({state, reason, count}, counts) do
    counts = Map.update!(counts, state || :uninspected, &(&1 + count))
    add_failure_count(counts, state, reason, count)
  end

  defp add_failure_count(counts, :failed, reason, count) do
    %{counts | failure_reasons: Map.update(counts.failure_reasons, reason, count, &(&1 + count))}
  end

  defp add_failure_count(counts, _state, _reason, _count), do: counts

  @impl true
  def begin_inspection(file_id, token, job_id) do
    transaction(fn ->
      case current(file_id, token) do
        {:ok, inspection, file} when inspection.state in [:pending, :running] ->
          start_running(inspection, file, job_id)

        _ ->
          {:ok, :stale}
      end
    end)
  end

  @impl true
  def complete_inspection(file_id, token, media) do
    transaction(fn ->
      case current(file_id, token) do
        {:ok, inspection, file} when inspection.state == :running ->
          tracks = %{"items" => Enum.map(media.tracks, &stringify_track/1)}

          inspection
          |> InspectionSchema.changeset(%{
            state: :succeeded,
            format: media.format,
            duration_ms: media.duration_ms,
            tracks: tracks,
            music_tags: if(media.music_tags, do: Map.from_struct(media.music_tags), else: nil),
            failure_reason: nil,
            finished_at: DateTime.utc_now()
          })
          |> Repo.update!(log: false)

          request_follow_up(file, inspection, media)
          :ok

        _ ->
          {:ok, :stale}
      end
    end)
  end

  @impl true
  def fail_inspection(file_id, token, reason) do
    transaction(fn ->
      case current(file_id, token) do
        {:ok, inspection, _file} when inspection.state in [:pending, :running] ->
          inspection
          |> InspectionSchema.changeset(%{
            state: :failed,
            failure_reason: reason,
            finished_at: DateTime.utc_now()
          })
          |> Repo.update!()

          :ok

        _ ->
          {:ok, :stale}
      end
    end)
  end

  defp current(file_id, token) do
    file = Repo.one(from row in MediaFileSchema, where: row.id == ^file_id, lock: "FOR UPDATE")

    inspection =
      Repo.one(
        from row in InspectionSchema, where: row.media_file_id == ^file_id, lock: "FOR UPDATE"
      )

    if inspection && file && inspection.token == token && file.availability == :available &&
         file.revision == inspection.observed_revision,
       do: {:ok, inspection, file},
       else: :stale
  end

  defp request_follow_up(file, inspection, media) do
    if Repo.get!(LibrarySchema, file.library_id).content_type == :music do
      Music.request_import_in_transaction!(Repo, %{
        file_id: file.id,
        revision: file.revision,
        inspection_token: inspection.token
      })
    else
      EctoSubtitleRepository.request_in_transaction!(file, media)
    end
  end

  defp stringify_track(track) do
    track
    |> Map.from_struct()
    |> Map.new(fn {key, value} ->
      {Atom.to_string(key), if(key == :kind, do: Atom.to_string(value), else: value)}
    end)
  end

  defp transaction(operation), do: Transaction.run(operation, :unavailable)

  defp start_running(inspection, file, job_id) do
    library = Repo.get!(LibrarySchema, file.library_id)
    attrs = %{state: :running, started_at: DateTime.utc_now()}
    attrs = if job_id, do: Map.put(attrs, :job_id, job_id), else: attrs
    Repo.update!(InspectionSchema.changeset(inspection, attrs))

    {:ok, MediaFileMapper.to_media_file(file), LibraryMapper.to_library(library)}
  end

  @impl true
  def reconcile_jobs(now) do
    result = ObanJobRecovery.reconcile(now)

    # Also enqueues subtitle extraction for inspections that never had one, such as earlier ones.
    case EctoSubtitleRepository.request_missing() do
      :ok -> result
      {:error, :unavailable} -> %{result | error: :unavailable}
    end
  end
end
