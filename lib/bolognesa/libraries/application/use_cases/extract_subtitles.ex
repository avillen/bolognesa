defmodule Bolognesa.Libraries.Application.UseCases.ExtractSubtitles do
  @moduledoc """
  Extracts the pending text subtitle tracks of a file revision, or of a sidecar, in one pass,
  storing each track's outcome so it is never extracted again for that version.
  """

  alias Bolognesa.Infrastructure.Observability.Events
  alias Bolognesa.Libraries.Application.Ports.Repositories.SubtitleRepository
  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Domain.Policies.SubtitleExtraction

  @permanent [:unreadable, :invalid_output]
  @transient SubtitleExtraction.transient_failures()
  # A rescan records the changed file as a new version, which is extracted again.
  @changed [:source_changed, :unsafe_entry]

  @type result :: :ok | {:error, SubtitleExtractor.failure() | :storage_unavailable}

  @spec call(
          MediaFile.id(),
          SubtitleRepository.version(),
          pos_integer(),
          SubtitleRepository.adapter(),
          SubtitleExtractor.adapter(),
          integer() | nil
        ) :: result()
  def call(file_id, version, attempt, repository, extractor, job_id \\ nil) do
    metadata =
      Map.merge(version_id(version), %{file_id: file_id, job_id: job_id, attempt: attempt})

    started = Events.started_at()

    case repository.begin_extraction(file_id, version) do
      {:ok, :stale} ->
        observe(:stale, metadata, started, :stale_attempt)
        :ok

      {:ok, file, library, indexes} ->
        metadata = Map.put(metadata, :library_id, library.id)
        Events.emit(:libraries, :subtitles, :started, metadata)

        context = %{
          file_id: file_id,
          version: version,
          indexes: indexes,
          attempt: attempt,
          repository: repository,
          metadata: metadata,
          started: started
        }

        finish(context, extractor.extract(library, file, indexes))

      {:error, :unavailable} ->
        observe(:retryable, metadata, started, :storage_unavailable)
        {:error, :storage_unavailable}
    end
  end

  defp version_id({:sidecar, id}), do: %{sidecar_id: id}
  defp version_id(revision), do: %{revision: revision}

  defp finish(context, {:ok, outcomes}), do: store(context, outcomes, :completed, nil, :ok)

  defp finish(context, {:error, reason}) when reason in @permanent,
    do: store(context, failed(context, reason), :failed, reason, :ok)

  defp finish(context, {:error, reason}) when reason in @transient do
    if context.attempt >= SubtitleExtraction.max_attempts() do
      store(context, failed(context, reason), :failed, reason, {:error, reason})
    else
      observe(:retryable, context.metadata, context.started, reason)
      {:error, reason}
    end
  end

  defp finish(context, {:error, reason}) when reason in @changed do
    observe(:stale, context.metadata, context.started, reason)
    :ok
  end

  defp failed(context, reason), do: Map.new(context.indexes, &{&1, {:error, reason}})

  defp store(context, outcomes, event, reason, result) do
    case context.repository.store_extraction(context.file_id, context.version, outcomes) do
      :ok ->
        observe(event, context.metadata, context.started, reason)
        result

      {:ok, :stale} ->
        observe(:stale, context.metadata, context.started, :stale_attempt)
        :ok

      {:error, :unavailable} ->
        metadata = Map.put(context.metadata, :failure_stage, :persistence)
        observe(:retryable, metadata, context.started, :storage_unavailable)
        {:error, :storage_unavailable}
    end
  end

  defp observe(outcome, metadata, started, reason) do
    metadata = if reason, do: Map.put(metadata, :reason, reason), else: metadata

    Events.emit(:libraries, :subtitles, outcome, metadata, %{
      duration_ms: Events.elapsed(started)
    })
  end
end
