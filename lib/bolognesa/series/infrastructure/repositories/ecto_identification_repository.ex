defmodule Bolognesa.Series.Infrastructure.Repositories.EctoIdentificationRepository do
  alias Ecto.UUID
  @moduledoc false
  import Ecto.Query

  @behaviour Bolognesa.Series.Application.Ports.Repositories.IdentificationRepository

  alias Bolognesa.Infrastructure.Jobs.IdentificationRecovery
  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.EpisodeSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.SeasonSchema
  alias Bolognesa.Infrastructure.Persistence.SeriesIdentificationEpisodeSchema
  alias Bolognesa.Infrastructure.Persistence.SeriesIdentificationSchema
  alias Bolognesa.Repo
  alias Bolognesa.Series.Domain.Entities.Identification
  alias Bolognesa.Series.Domain.ReadModels.FileToIdentify
  alias Bolognesa.Series.Infrastructure.Repositories.EctoIdentificationRepository.DecisionStore
  alias Bolognesa.Series.Infrastructure.Repositories.EctoIdentificationRepository.EntryStore
  alias Bolognesa.Series.Infrastructure.Repositories.EctoIdentificationRepository.RequestWriter
  alias Bolognesa.Series.Infrastructure.Repositories.IdentificationMapper
  alias Bolognesa.Series.Infrastructure.Repositories.IdentifiedSeriesWriter

  @spec request_batch!(Bolognesa.Series.transaction_repository(), [
          Bolognesa.Series.request_entry()
        ]) ::
          non_neg_integer()
  def request_batch!(repo, entries), do: RequestWriter.request_batch!(repo, entries)

  @spec delete_library!(Bolognesa.Series.transaction_repository(), pos_integer()) :: :ok
  def delete_library!(repo, library_id) do
    files = from(file in MediaFileSchema, where: file.library_id == ^library_id, select: file.id)

    decisions =
      from(row in SeriesIdentificationSchema, where: row.media_file_id in subquery(files))

    if repo.exists?(where(decisions, [row], row.state == :pending)),
      do: repo.rollback(:identification_in_progress)

    series_ids =
      repo.all(
        from(link in SeriesIdentificationEpisodeSchema,
          join: episode in EpisodeSchema,
          on: episode.id == link.episode_id,
          join: season in SeasonSchema,
          on: season.id == episode.season_id,
          where: link.identification_id in subquery(select(decisions, [row], row.id)),
          distinct: true,
          select: season.series_id
        ),
        log: false
      )

    # Deleting the decisions also deletes their episode links.
    repo.delete_all(decisions, log: false)
    IdentifiedSeriesWriter.delete_orphaned_series!(series_ids)
  end

  @impl true
  def fetch_file(id) do
    Availability.run(fn ->
      case Repo.get(MediaFileSchema, id, log: false) do
        %{availability: :available} = file -> {:ok, file_projection(file)}
        _ -> :not_found
      end
    end)
  end

  @impl true
  def complete_series(file_id, token, candidates, selection, reason) do
    transaction(fn ->
      case current(file_id, token) do
        {:ok, identification, _projection} when identification.state == :pending ->
          complete_series_current(identification, candidates, selection, reason)

        _ ->
          {:ok, :stale}
      end
    end)
  end

  @impl true
  def correct_series(file_id, expected_revision, choice) do
    transaction(fn ->
      file = Repo.get(lock(MediaFileSchema, "FOR UPDATE"), file_id)
      correct_series_current(file, expected_revision, choice)
    end)
  end

  defp complete_series_current(identification, candidates, selection, reason) do
    ids = selected_ids(selection)
    complete_decision!(identification, ids, candidates, ids == [], reason, part_number(selection))
    :ok
  end

  defp part_number(%{part_number: part}), do: part
  defp part_number(_), do: nil

  defp selected_ids(nil), do: []
  defp selected_ids(selection), do: IdentifiedSeriesWriter.upsert!(selection)

  defp correct_series_current(nil, _revision, _choice), do: {:error, :not_found}

  defp correct_series_current(file, expected_revision, choice) do
    cond do
      file.availability != :available -> {:error, :not_found}
      file_projection(file).content_type != :series -> {:error, :wrong_content_type}
      file.revision != expected_revision -> {:error, :source_changed}
      true -> save_series_correction(file, choice)
    end
  end

  defp save_series_correction(file, choice) do
    existing = DecisionStore.lock(Repo, file.id)
    ids = if choice == :unidentified, do: [], else: IdentifiedSeriesWriter.upsert!(choice)
    save_correction(existing, file, ids, part_number(choice))
  end

  defp file_projection(file) do
    library = Repo.get!(LibrarySchema, file.library_id, log: false)

    %FileToIdentify{
      relative_path: file.relative_path,
      revision: file.revision,
      content_type: library.content_type
    }
  end

  @spec get(pos_integer()) ::
          {:ok, Identification.t()} | {:error, :not_found | :unavailable}
  def get(file_id) do
    Availability.run(fn ->
      case DecisionStore.get(Repo, file_id) do
        nil -> {:error, :not_found}
        row -> {:ok, decision(row)}
      end
    end)
  end

  @spec begin_identification(pos_integer(), Identification.token(), integer() | nil) ::
          {:ok, :stale} | {:ok, FileToIdentify.t()} | {:error, :unavailable}
  @impl true
  def begin_identification(file_id, token, job_id) do
    transaction(fn ->
      case current(file_id, token) do
        {:ok, identification, projection} when identification.state == :pending ->
          start_pending_identification(identification, projection, job_id)

        _ ->
          {:ok, :stale}
      end
    end)
  end

  @spec fail(
          pos_integer(),
          Identification.token(),
          Bolognesa.Series.Application.Ports.Repositories.IdentificationRepository.failure_reason()
        ) ::
          :ok | {:ok, :stale} | {:error, :unavailable}
  @impl true
  def fail(file_id, token, reason) do
    transaction(fn ->
      case current(file_id, token) do
        {:ok, identification, _projection} when identification.state == :pending ->
          {:ok, failed} =
            Identification.fail(
              decision(identification),
              Atom.to_string(reason),
              DateTime.utc_now()
            )

          DecisionStore.save!(Repo, identification, failed)

          :ok

        _ ->
          {:ok, :stale}
      end
    end)
  end

  @spec retry(pos_integer()) ::
          {:ok, Identification.t()} | {:error, :not_found | :manual_locked | :unavailable}
  @impl true
  def retry(file_id) do
    transaction(fn ->
      file =
        Repo.get(lock(MediaFileSchema, "FOR UPDATE"), file_id, log: false)

      identification = DecisionStore.lock(Repo, file_id)

      cond do
        is_nil(file) ->
          {:error, :not_found}

        file.availability != :available ->
          {:error, :not_found}

        file_projection(file).content_type != :series ->
          {:error, :wrong_content_type}

        identification && identification.origin == :manual ->
          {:error, :manual_locked}

        true ->
          request_retry(file)
      end
    end)
  end

  @spec reconcile_jobs_result(DateTime.t()) ::
          {:ok, non_neg_integer()} | {:error, :unavailable, non_neg_integer()}
  @impl true
  def reconcile_jobs_result(now) do
    Availability.run(
      fn ->
        IdentificationRecovery.interrupted(Repo, now, SeriesIdentificationSchema, :series)
        |> Enum.reduce({:ok, 0}, &recover_interrupted/2)
      end,
      unavailable: {:error, :unavailable, 0}
    )
  end

  defp recover_interrupted({file_id, token, state}, result) do
    reason = if state == "discarded", do: :attempts_exhausted, else: :unexpected_failure
    recovery_result(fail(file_id, token, reason), result)
  end

  defp recovery_result(:ok, {:ok, count}), do: {:ok, count + 1}
  defp recovery_result(:ok, {:error, :unavailable, count}), do: {:error, :unavailable, count + 1}

  defp recovery_result({:error, :unavailable}, result),
    do: {:error, :unavailable, elem(result, tuple_size(result) - 1)}

  defp recovery_result({:ok, :stale}, result), do: result

  defp start_pending_identification(identification, projection, job_id) do
    {:ok, started} = Identification.start(decision(identification), job_id, DateTime.utc_now())
    DecisionStore.save!(Repo, identification, started)
    {:ok, projection}
  end

  defp request_retry(file) do
    RequestWriter.request_batch!(Repo, [
      %{file_id: file.id, revision: file.revision, requested?: true}
    ])

    get(file.id)
  end

  defp current(file_id, token) do
    file =
      Repo.get(lock(MediaFileSchema, "FOR UPDATE"), file_id, log: false)

    identification = DecisionStore.lock(Repo, file_id)
    projection = file && file_projection(file)

    if projection && projection.content_type == :series && identification &&
         identification.token == token &&
         identification.origin != :manual && file.availability == :available &&
         file.revision == identification.observed_revision,
       do: {:ok, identification, projection},
       else: :stale
  end

  defp candidate_data(candidate) do
    candidate |> Map.from_struct() |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
  end

  defp decision(row) do
    IdentificationMapper.to_domain(row, EntryStore.ids(Repo, row.id))
  end

  defp complete_decision!(row, ids, candidates, needs_review, reason, part) do
    result = %{
      part_number: part,
      candidate_data: %{"items" => Enum.map(Enum.take(candidates, 5), &candidate_data/1)},
      needs_review?: needs_review,
      failure_reason: if(reason, do: Atom.to_string(reason), else: nil)
    }

    {:ok, completed} = Identification.complete(decision(row), ids, result, DateTime.utc_now())
    saved = DecisionStore.save!(Repo, row, completed)
    EntryStore.replace!(Repo, saved.id, completed.episode_ids)
  end

  defp save_correction(existing, file, ids, part) do
    token = UUID.generate()
    base = correction_base(existing, file, token)
    removed_ids = base.episode_ids -- ids

    {:ok, corrected} =
      Identification.correct(base, file.revision, token, ids, DateTime.utc_now(), part)

    saved = DecisionStore.save!(Repo, existing, corrected)
    EntryStore.replace!(Repo, saved.id, corrected.episode_ids)
    IdentifiedSeriesWriter.delete_orphaned!(removed_ids)
    {:ok, IdentificationMapper.to_domain(saved, ids)}
  end

  defp correction_base(nil, file, token) do
    {:ok, pending} = Identification.new(file.id, file.revision, token)
    pending
  end

  defp correction_base(existing, _file, _token), do: decision(existing)

  defp transaction(fun) do
    Availability.run(
      fn ->
        case Repo.transaction(fun) do
          {:ok, value} -> value
          {:error, :invalid_response} = error -> error
          {:error, _} -> {:error, :unavailable}
        end
      end,
      failures: [:connection, :query, :constraint, :invalid_changeset]
    )
  end
end
