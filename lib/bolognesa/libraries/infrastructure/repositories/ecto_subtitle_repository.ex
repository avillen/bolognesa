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
  of earlier revisions and enqueues one extraction per text subtitle track.
  """
  @spec request_in_transaction!(MediaFileSchema.t(), TechnicalMedia.t()) :: :ok
  def request_in_transaction!(file, media) do
    Repo.delete_all(
      from(row in SubtitleTrackSchema,
        where: row.media_file_id == ^file.id and row.observed_revision != ^file.revision
      ),
      log: false
    )

    for track <- media.tracks, TechnicalTrack.text_subtitle?(track),
        do: ObanSubtitleJob.insert!(file.id, file.revision, track.index)

    :ok
  end

  @impl true
  def begin_extraction(file_id, revision, stream_index) do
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
          left_join: stored in SubtitleTrackSchema,
          on:
            stored.media_file_id == file.id and stored.observed_revision == file.revision and
              stored.stream_index == ^stream_index,
          where: file.id == ^file_id and file.revision == ^revision,
          where: file.availability == :available and library.content_type != :music,
          where: is_nil(stored.media_file_id),
          select: {file, library, inspection.tracks}

      case Repo.one(query, log: false) do
        {file, library, tracks} ->
          if text_track?(tracks, stream_index),
            do: {:ok, MediaFileMapper.to_media_file(file), LibraryMapper.to_library(library)},
            else: {:ok, :stale}

        nil ->
          {:ok, :stale}
      end
    end)
  end

  @impl true
  def store_extraction(file_id, revision, stream_index, outcome) do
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

        if current, do: insert(file_id, revision, stream_index, outcome), else: {:ok, :stale}
      end,
      :unavailable
    )
  end

  defp insert(file_id, revision, stream_index, outcome) do
    {webvtt, reason} =
      case outcome do
        {:ok, webvtt} -> {webvtt, nil}
        {:error, reason} -> {nil, reason}
      end

    Repo.insert!(
      %SubtitleTrackSchema{
        media_file_id: file_id,
        observed_revision: revision,
        stream_index: stream_index,
        webvtt: webvtt,
        failure_reason: reason,
        inserted_at: DateTime.utc_now()
      },
      on_conflict: :nothing,
      log: false
    )

    :ok
  end

  defp text_track?(%{"items" => items}, stream_index) when is_list(items) do
    Enum.any?(items, fn
      %{"kind" => "subtitle", "index" => ^stream_index, "codec" => codec} ->
        TechnicalTrack.text_subtitle?(%TechnicalTrack{
          kind: :subtitle,
          index: stream_index,
          codec: codec
        })

      _ ->
        false
    end)
  end

  defp text_track?(_tracks, _stream_index), do: false
end
