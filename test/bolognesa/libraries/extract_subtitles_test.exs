defmodule Bolognesa.Libraries.ExtractSubtitleTest do
  use Bolognesa.DataCase, async: false
  use Oban.Testing, repo: Bolognesa.Repo

  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.SubtitleTrackSchema
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewMediaFile
  alias Bolognesa.Libraries.Domain.ValueObjects.Inspection.TechnicalMedia
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoInspectionRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoSubtitleRepository

  defmodule Extractor do
    @moduledoc false
    @behaviour Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor

    @impl true
    def extract(_library, _file, stream_index) do
      send(self(), {:extracted, stream_index})
      Process.get(:extraction, {:ok, "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nHola\n"})
    end
  end

  @tracks [
    %{kind: :video, codec: "h264", index: 0},
    %{kind: :subtitle, codec: "subrip", index: 2, language: "spa"},
    %{kind: :subtitle, codec: "hdmv_pgs_subtitle", index: 3, language: "eng"},
    %{kind: :subtitle, codec: "ass", index: 4, forced?: true}
  ]

  setup do
    library =
      %LibrarySchema{}
      |> LibrarySchema.changeset(%{
        name: "Subtitles",
        path: "/subtitles-#{System.unique_integer([:positive])}"
      })
      |> Repo.insert!()

    {:ok, scan} = EctoScanRepository.request(library.id)
    {:ok, running, _} = EctoScanRepository.begin_attempt(scan.id, 1)

    {:ok, entry} =
      NewMediaFile.new(%{
        relative_path: "film.mkv",
        size_bytes: 5,
        modified_at: ~U[2026-10-03 00:00:00Z]
      })

    {:ok, _} = EctoScanRepository.save_batch(scan.id, running.generation, [entry])
    inspection = Repo.one!(InspectionSchema)
    {:ok, media} = TechnicalMedia.new(%{format: "matroska", duration_ms: 2_500, tracks: @tracks})
    file_id = inspection.media_file_id

    {:ok, _file, _library} =
      EctoInspectionRepository.begin_inspection(file_id, inspection.token, nil)

    :ok = EctoInspectionRepository.complete_inspection(file_id, inspection.token, media)
    %{file_id: file_id, media: media}
  end

  test "a video inspection enqueues one extraction per text subtitle track", %{file_id: id} do
    jobs = all_enqueued(queue: "subtitle_extractions")
    assert Enum.all?(jobs, &match?(%{"media_file_id" => ^id, "revision" => 1}, &1.args))
    assert jobs |> Enum.map(& &1.args["stream_index"]) |> Enum.sort() == [2, 4]
  end

  test "a track is extracted once per revision", %{file_id: id} do
    assert :ok = perform(id, 1, 2)
    assert_received {:extracted, 2}

    assert %{webvtt: "WEBVTT" <> _, failure_reason: nil} =
             Repo.get_by!(SubtitleTrackSchema, media_file_id: id, stream_index: 2)

    assert :ok = perform(id, 1, 2)
    refute_received {:extracted, _}
  end

  test "transient failures retry and the last attempt stores the failure", %{file_id: id} do
    Process.put(:extraction, {:error, :timeout})
    assert {:error, :timeout} = perform(id, 1, 4)
    assert Repo.all(SubtitleTrackSchema) == []

    assert {:error, :timeout} = perform(id, 1, 4, 3)
    assert %{webvtt: nil, failure_reason: :timeout} = Repo.one!(SubtitleTrackSchema)

    assert_received {:extracted, 4}
    assert_received {:extracted, 4}
    assert :ok = perform(id, 1, 4)
    refute_received {:extracted, _}
  end

  test "unreadable tracks fail at once and changed files store nothing", %{file_id: id} do
    Process.put(:extraction, {:error, :source_changed})
    assert :ok = perform(id, 1, 2)
    assert Repo.all(SubtitleTrackSchema) == []

    Process.put(:extraction, {:error, :unreadable})
    assert :ok = perform(id, 1, 2)
    assert %{failure_reason: :unreadable} = Repo.one!(SubtitleTrackSchema)
  end

  test "other revisions, image tracks and unknown indexes are never extracted", %{file_id: id} do
    for {revision, index} <- [{2, 2}, {1, 3}, {1, 9}] do
      assert :ok = perform(id, revision, index)
    end

    refute_received {:extracted, _}
    assert {:cancel, :unexpected_failure} = SubtitleWorker.perform(%Oban.Job{args: %{}}, nil, nil)
  end

  test "a new revision drops the tracks of earlier ones", %{file_id: id, media: media} do
    assert :ok = perform(id, 1, 2)
    file = Repo.get!(MediaFileSchema, id)

    {:ok, :ok} =
      Repo.transaction(fn ->
        EctoSubtitleRepository.request_in_transaction!(%{file | revision: 2}, media)
      end)

    assert Repo.all(SubtitleTrackSchema) == []
  end

  defp perform(id, revision, index, attempt \\ 1) do
    job = %Oban.Job{
      id: 1,
      attempt: attempt,
      args: %{"media_file_id" => id, "revision" => revision, "stream_index" => index}
    }

    SubtitleWorker.perform(job, EctoSubtitleRepository, Extractor)
  end
end
