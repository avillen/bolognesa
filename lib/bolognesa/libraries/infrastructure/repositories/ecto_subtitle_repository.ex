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
  alias Bolognesa.Libraries.Infrastructure.Repositories.LibraryMapper
  alias Bolognesa.Libraries.Infrastructure.Repositories.MediaFileMapper
  alias Bolognesa.Libraries.Infrastructure.Repositories.Transaction
  alias Bolognesa.Repo

  @doc """
  Within the caller's transaction, after a video file's inspection succeeds: drops the tracks
  of earlier revisions and the failures of this one, so a new inspection retries them, and
  enqueues the revision's extraction when some text subtitle track has nothing stored.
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

    text = for track <- media.tracks, TechnicalTrack.text_subtitle?(track), do: track.index

    if text -- stored_indexes(file.id, file.revision) != [],
      do: ObanSubtitleJob.insert!(file.id, file.revision)

    :ok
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
        {:ok, track} <- [TechnicalTrack.new(%{kind: :subtitle, index: index, codec: codec})],
        TechnicalTrack.text_subtitle?(track),
        do: track.index
  end

  defp text_indexes(_tracks), do: []
end
