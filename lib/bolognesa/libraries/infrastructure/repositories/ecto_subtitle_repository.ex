defmodule Bolognesa.Libraries.Infrastructure.Repositories.EctoSubtitleRepository do
  @moduledoc false
  @behaviour Bolognesa.Libraries.Application.Ports.Repositories.SubtitleRepository

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.SubtitleTrackSchema
  alias Bolognesa.Libraries.Domain.ValueObjects.Inspection.TechnicalMedia
  alias Bolognesa.Libraries.Domain.ValueObjects.Inspection.TechnicalTrack
  alias Bolognesa.Libraries.Infrastructure.Jobs.Oban.ObanSubtitleJob
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker
  alias Bolognesa.Libraries.Infrastructure.Repositories.LibraryMapper
  alias Bolognesa.Libraries.Infrastructure.Repositories.MediaFileMapper
  alias Bolognesa.Libraries.Infrastructure.Repositories.Transaction
  alias Bolognesa.Repo

  @backfill_batch 100

  @doc """
  Within the caller's transaction, after a video file's inspection succeeds: drops the tracks
  of earlier revisions and the failures of this one, so a new inspection retries them, and
  enqueues the revision's extraction when it has text subtitle tracks.
  """
  @spec request_in_transaction!(MediaFileSchema.t(), TechnicalMedia.t()) :: :ok
  def request_in_transaction!(file, media) do
    Repo.delete_all(
      from(row in SubtitleTrackSchema,
        where: row.media_file_id == ^file.id,
        where: row.observed_revision != ^file.revision or not is_nil(row.failure_reason)
      ),
      log: false
    )

    if Enum.any?(media.tracks, &TechnicalTrack.text_subtitle?/1),
      do: ObanSubtitleJob.insert!(file.id, file.revision)

    :ok
  end

  @doc """
  Enqueues the extraction of up to #{@backfill_batch} inspected video files whose text
  subtitle tracks have nothing stored and whose revision never had an extraction job, such
  as files inspected before extraction existed or whose job was lost. Stored failures and
  revisions already attempted are left alone, so nothing is retried in a loop.
  """
  @spec request_missing() :: :ok | {:error, :unavailable}
  def request_missing do
    Transaction.run(
      fn ->
        for {file_id, revision} <- Repo.all(missing_query(), log: false),
            do: ObanSubtitleJob.insert!(file_id, revision)

        :ok
      end,
      :unavailable
    )
  end

  # Raw SQL: Ecto cannot expand the stored track list or read job arguments as columns.
  defp missing_query do
    any_job =
      from job in Oban.Job,
        where: job.worker == ^inspect(SubtitleWorker),
        where:
          fragment("(?->>'media_file_id')::bigint", job.args) == parent_as(:file).id and
            fragment("(?->>'revision')::integer", job.args) == parent_as(:file).revision,
        select: 1

    from file in MediaFileSchema,
      as: :file,
      join: library in LibrarySchema,
      on: library.id == file.library_id,
      join: inspection in InspectionSchema,
      on:
        inspection.media_file_id == file.id and inspection.observed_revision == file.revision and
          inspection.state == :succeeded,
      where: file.availability == :available and library.content_type != :music,
      where:
        fragment(
          """
          EXISTS (SELECT 1 FROM jsonb_array_elements(?->'items') AS track
            WHERE track->>'kind' = 'subtitle' AND track->>'codec' = ANY(?)
              AND jsonb_typeof(track->'index') = 'number'
              AND NOT EXISTS (SELECT 1 FROM subtitle_tracks AS stored
                WHERE stored.media_file_id = ? AND stored.observed_revision = ?
                  AND stored.stream_index = (track->>'index')::integer))
          """,
          inspection.tracks,
          type(^TechnicalTrack.text_subtitle_codecs(), {:array, :string}),
          file.id,
          file.revision
        ),
      where: not exists(any_job),
      order_by: file.id,
      limit: @backfill_batch,
      select: {file.id, file.revision}
  end

  @impl true
  def begin_extraction(file_id, revision) do
    Availability.run(fn ->
      query =
        from file in MediaFileSchema,
          join: library in LibrarySchema,
          on: library.id == file.library_id,
          join: inspection in InspectionSchema,
          on:
            inspection.media_file_id == file.id and
              inspection.observed_revision == file.revision and
              inspection.state == :succeeded,
          where: file.id == ^file_id and file.revision == ^revision,
          where: file.availability == :available and library.content_type != :music,
          select: {file, library, inspection.tracks}

      with {file, library, tracks} <- Repo.one(query, log: false),
           [_ | _] = indexes <- text_indexes(tracks) -- stored_indexes(file_id, revision) do
        {:ok, MediaFileMapper.to_media_file(file), LibraryMapper.to_library(library), indexes}
      else
        _ -> {:ok, :stale}
      end
    end)
  end

  @impl true
  def store_extraction(file_id, revision, outcomes) do
    Transaction.run(
      fn ->
        current =
          Repo.one(
            from(file in MediaFileSchema,
              where: file.id == ^file_id and file.revision == ^revision,
              where: file.availability == :available,
              select: file.id,
              lock: "FOR UPDATE"
            ),
            log: false
          )

        if current, do: insert(file_id, revision, outcomes), else: {:ok, :stale}
      end,
      :unavailable
    )
  end

  defp insert(file_id, revision, outcomes) do
    now = DateTime.utc_now()

    rows =
      for {stream_index, outcome} <- outcomes do
        {webvtt, reason} =
          case outcome do
            {:ok, webvtt} -> {webvtt, nil}
            {:error, reason} -> {nil, reason}
          end

        %{
          media_file_id: file_id,
          observed_revision: revision,
          stream_index: stream_index,
          webvtt: webvtt,
          failure_reason: reason,
          inserted_at: now
        }
      end

    Repo.insert_all(SubtitleTrackSchema, rows, on_conflict: :nothing, log: false)
    :ok
  end

  defp stored_indexes(file_id, revision) do
    Repo.all(
      from(row in SubtitleTrackSchema,
        where: row.media_file_id == ^file_id and row.observed_revision == ^revision,
        select: row.stream_index
      ),
      log: false
    )
  end

  defp text_indexes(%{"items" => items}) when is_list(items) do
    for %{"kind" => "subtitle", "index" => index, "codec" => codec} <- items,
        text_track?(index, codec),
        do: index
  end

  defp text_indexes(_tracks), do: []

  defp text_track?(index, codec) do
    TechnicalTrack.text_subtitle?(%TechnicalTrack{kind: :subtitle, index: index, codec: codec})
  end
end
