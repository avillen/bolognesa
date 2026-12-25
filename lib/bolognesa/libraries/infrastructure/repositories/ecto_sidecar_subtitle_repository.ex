defmodule Bolognesa.Libraries.Infrastructure.Repositories.EctoSidecarSubtitleRepository do
  @moduledoc false
  @behaviour Bolognesa.Libraries.Application.Ports.Repositories.SubtitleRepository

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.SidecarSubtitleSchema
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Domain.Policies.SubtitleExtraction
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewSidecarSubtitle
  alias Bolognesa.Libraries.Infrastructure.Jobs.Oban.ObanSubtitleJob
  alias Bolognesa.Libraries.Infrastructure.Repositories.LibraryMapper
  alias Bolognesa.Libraries.Infrastructure.Repositories.MediaFileMapper
  alias Bolognesa.Repo

  @observed_fields [:media_file_id, :file_name, :size_bytes, :modified_at, :language, :forced]

  @doc """
  Within the caller's transaction, makes the stored sidecars of the given files match the ones
  observed next to them, keeping the unchanged ones, and enqueues the conversions pending.
  """
  @spec replace_in_transaction!(%{MediaFile.id() => [NewSidecarSubtitle.t()]}) :: :ok
  def replace_in_transaction!(sidecars_by_file) do
    file_ids = Map.keys(sidecars_by_file)
    query = from row in SidecarSubtitleSchema, where: row.media_file_id in ^file_ids
    fields = from row in query, select: {map(row, ^@observed_fields), row.id}

    observed =
      for {file_id, sidecars} <- sidecars_by_file, sidecar <- sidecars, do: row(file_id, sidecar)

    stored = Map.new(Repo.all(fields, log: false))
    obsolete = stored |> Map.drop(observed) |> Map.values()
    new = Enum.reject(observed, &Map.has_key?(stored, &1))

    Repo.delete_all(from(row in SidecarSubtitleSchema, where: row.id in ^obsolete), log: false)
    Repo.insert_all(SidecarSubtitleSchema, new, log: false)

    from(row in pending(query), select: {row.media_file_id, row.id}, order_by: row.id)
    |> Repo.all(log: false)
    |> Enum.each(fn {file_id, id} -> ObanSubtitleJob.insert!(file_id, {:sidecar, id}) end)
  end

  @impl true
  def begin_extraction(file_id, {:sidecar, id}) do
    Availability.run(fn ->
      query =
        from row in pending(SidecarSubtitleSchema),
          join: file in MediaFileSchema,
          on: file.id == row.media_file_id,
          join: library in LibrarySchema,
          on: library.id == file.library_id,
          where: row.id == ^id and file.id == ^file_id and file.availability == :available,
          select: {row, file, library}

      case Repo.one(query, log: false) do
        nil ->
          {:ok, :stale}

        {row, file, library} ->
          {:ok, sidecar_file(file, row), LibraryMapper.to_library(library), [0]}
      end
    end)
  end

  @impl true
  def store_extraction(file_id, {:sidecar, id}, %{0 => outcome}) do
    {webvtt, reason} =
      case outcome do
        {:ok, webvtt} -> {webvtt, nil}
        {:error, reason} -> {nil, reason}
      end

    Availability.run(fn ->
      query =
        from row in pending(SidecarSubtitleSchema),
          where: row.id == ^id and row.media_file_id == ^file_id

      case Repo.update_all(query, [set: [webvtt: webvtt, failure_reason: reason]], log: false) do
        {1, _} -> :ok
        {0, _} -> {:ok, :stale}
      end
    end)
  end

  # A transient failure is stored too, but the next scan tries it again.
  defp pending(query) do
    from row in query,
      where: is_nil(row.webvtt),
      where:
        is_nil(row.failure_reason) or
          row.failure_reason in ^SubtitleExtraction.transient_failures()
  end

  defp row(file_id, sidecar) do
    %{microsecond: {microsecond, _precision}} = sidecar.modified_at

    %{
      media_file_id: file_id,
      file_name: sidecar.name,
      size_bytes: sidecar.size_bytes,
      modified_at: %{sidecar.modified_at | microsecond: {microsecond, 6}},
      language: sidecar.language,
      forced: sidecar.forced?
    }
  end

  defp sidecar_file(file, row) do
    video_name = Path.basename(file.relative_path)
    relative_path = String.replace_suffix(file.relative_path, video_name, row.file_name)

    %{
      MediaFileMapper.to_media_file(file)
      | relative_path: relative_path,
        size_bytes: row.size_bytes,
        modified_at: row.modified_at
    }
  end
end
