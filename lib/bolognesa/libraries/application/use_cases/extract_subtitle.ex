defmodule Bolognesa.Libraries.Application.UseCases.ExtractSubtitle do
  @moduledoc "Extracts one embedded text subtitle track of a file revision, at most once."

  alias Bolognesa.Infrastructure.Observability.Events
  alias Bolognesa.Libraries.Application.Ports.Repositories.SubtitleRepository
  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Domain.Entities.MediaFile

  @permanent [:unreadable, :invalid_output]
  @transient [:timeout, :tool_unavailable, :source_inaccessible]
  # A rescan records the changed file as a new revision, which is extracted again.
  @changed [:source_changed, :unsafe_entry]
  @max_attempts 3

  @type result :: :ok | {:error, SubtitleExtractor.failure() | :storage_unavailable}

  @spec max_attempts() :: pos_integer()
  def max_attempts, do: @max_attempts

  @spec call(
          MediaFile.id(),
          SubtitleRepository.revision(),
          SubtitleRepository.stream_index(),
          pos_integer(),
          SubtitleRepository.adapter(),
          SubtitleExtractor.adapter(),
          integer() | nil
        ) :: result()
  def call(file_id, revision, stream_index, attempt, repository, extractor, job_id \\ nil) do
    metadata = %{file_id: file_id, revision: revision, job_id: job_id, attempt: attempt}
    started = Events.started_at()

    case repository.begin_extraction(file_id, revision, stream_index) do
      {:ok, :stale} ->
        observe(:stale, metadata, started, :stale_attempt)
        :ok

      {:ok, file, library} ->
        metadata = Map.put(metadata, :library_id, library.id)
        Events.emit(:libraries, :subtitles, :started, metadata)

        context = %{
          key: {file_id, revision, stream_index},
          attempt: attempt,
          repository: repository,
          metadata: metadata,
          started: started
        }

        finish(context, extractor.extract(library, file, stream_index))

      {:error, :unavailable} ->
        observe(:retryable, metadata, started, :storage_unavailable)
        {:error, :storage_unavailable}
    end
  end

  defp finish(context, {:ok, webvtt}), do: store(context, {:ok, webvtt}, :completed, nil, :ok)

  defp finish(context, {:error, reason}) when reason in @permanent,
    do: store(context, {:error, reason}, :failed, reason, :ok)

  defp finish(context, {:error, reason}) when reason in @transient do
    if context.attempt >= @max_attempts do
      store(context, {:error, reason}, :failed, reason, {:error, reason})
    else
      observe(:retryable, context.metadata, context.started, reason)
      {:error, reason}
    end
  end

  defp finish(context, {:error, reason}) when reason in @changed do
    observe(:stale, context.metadata, context.started, reason)
    :ok
  end

  defp store(context, outcome, event, reason, result) do
    {file_id, revision, stream_index} = context.key

    case context.repository.store_extraction(file_id, revision, stream_index, outcome) do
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
