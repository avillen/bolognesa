defmodule Bolognesa.Libraries.ExtractSubtitlesTest do
  use Bolognesa.DataCase, async: false
  use Oban.Testing, repo: Bolognesa.Repo

  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.SubtitleTrackSchema
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewMediaFile
  alias Bolognesa.Libraries.Domain.ValueObjects.Inspection.TechnicalMedia
  alias Bolognesa.Libraries.Infrastructure.Jobs.Policies.SubtitlePolicy
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.InspectionWorker
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoInspectionRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoSubtitleRepository

  defmodule Extractor do
    @moduledoc false
    @behaviour Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor

    @webvtt "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nHola\n"

    @impl true
    def extract(_library, _file, stream_indexes) do
      send(self(), {:extracted, stream_indexes})
      default = fn indexes -> {:ok, Map.new(indexes, &{&1, {:ok, @webvtt}})} end
      Process.get(:extraction, default).(stream_indexes)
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

  test "a video inspection enqueues one extraction for its revision", %{file_id: id} do
    assert [%{args: %{"media_file_id" => ^id, "revision" => 1}}] =
             all_enqueued(worker: SubtitleWorker)
  end

  test "extraction waits on the inspection queue behind inspections" do
    assert [%{queue: queue, priority: priority}] = all_enqueued(worker: SubtitleWorker)
    inspection = InspectionWorker.new(%{}).changes
    assert queue == inspection.queue
    assert priority > Map.get(inspection, :priority, 0)
  end

  test "the text tracks are extracted together, once per revision", %{file_id: id} do
    observe([:completed])
    assert :ok = perform(id, 1)
    assert_received {:extracted, [2, 4]}
    assert_received {:event, :completed, %{file_id: ^id, revision: 1, attempt: 1}}
    assert [%{webvtt: "WEBVTT" <> _}, %{webvtt: "WEBVTT" <> _}] = stored()

    assert :ok = perform(id, 1)
    refute_received {:extracted, _}
  end

  test "a new inspection retries stored failures but keeps extracted tracks", %{
    file_id: id,
    media: media
  } do
    webvtt = "WEBVTT\n"
    Process.put(:extraction, fn _ -> {:error, :timeout} end)
    assert {:error, :timeout} = perform(id, 1)
    assert stored() == []
    assert {:error, :timeout} = perform(id, 1, 3)
    assert [%{failure_reason: :timeout}, %{failure_reason: :timeout}] = stored()

    reinspect(id, media)
    outcomes = %{2 => {:ok, webvtt}, 4 => {:error, :invalid_output}}
    Process.put(:extraction, fn _ -> {:ok, outcomes} end)
    assert :ok = perform(id, 1)
    assert [%{stream_index: 2, webvtt: ^webvtt}, %{failure_reason: :invalid_output}] = stored()

    reinspect(id, media)
    assert :ok = perform(id, 1)
    assert_received {:extracted, [4]}
    assert [%{stream_index: 2, webvtt: ^webvtt}, %{stream_index: 4}] = stored()
  end

  test "a new inspection enqueues nothing once every text track is stored", %{
    file_id: id,
    media: media
  } do
    assert :ok = perform(id, 1)
    Repo.delete_all(Oban.Job)
    reinspect(id, media)
    assert all_enqueued(worker: SubtitleWorker) == []
  end

  test "the job budget stays within the extraction and Lifeline limits" do
    assert [%{max_attempts: max_attempts}] = all_enqueued(worker: SubtitleWorker)
    assert max_attempts == SubtitlePolicy.max_attempts()
    assert SubtitleWorker.timeout(%Oban.Job{}) == SubtitlePolicy.timeout_ms()
    assert SubtitlePolicy.timeout_ms() > 600_000 and SubtitlePolicy.timeout_ms() < 900_000
  end

  test "unreadable files fail at once and changed files store nothing", %{file_id: id} do
    Process.put(:extraction, fn _ -> {:error, :source_changed} end)
    assert :ok = perform(id, 1)
    assert stored() == []

    observe([:failed])
    Process.put(:extraction, fn _ -> {:error, :unreadable} end)
    assert :ok = perform(id, 1)
    assert [%{failure_reason: :unreadable}, %{failure_reason: :unreadable}] = stored()
    assert_received {:event, :failed, %{file_id: ^id, revision: 1, reason: :unreadable}}
  end

  test "other revisions are never extracted", %{file_id: id} do
    assert :ok = perform(id, 2)
    refute_received {:extracted, _}
    assert {:cancel, :unexpected_failure} = SubtitleWorker.perform(%Oban.Job{args: %{}}, nil, nil)
  end

  test "a new revision drops the tracks of earlier ones", %{file_id: id, media: media} do
    assert :ok = perform(id, 1)
    file = Repo.get!(MediaFileSchema, id)

    {:ok, :ok} =
      Repo.transaction(fn ->
        EctoSubtitleRepository.request_in_transaction!(%{file | revision: 2}, media)
      end)

    assert stored() == []
  end

  defp observe(outcomes) do
    owner = self()
    handler = {__MODULE__, make_ref()}
    events = Enum.map(outcomes, &[:bolognesa, :libraries, :subtitles, &1])

    :ok =
      :telemetry.attach_many(
        handler,
        events,
        fn [_, _, _, outcome], _, metadata, _ -> send(owner, {:event, outcome, metadata}) end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  defp reinspect(id, media) do
    file = Repo.get!(MediaFileSchema, id)

    {:ok, :ok} =
      Repo.transaction(fn -> EctoSubtitleRepository.request_in_transaction!(file, media) end)
  end

  defp stored, do: Repo.all(from(row in SubtitleTrackSchema, order_by: row.stream_index))

  defp perform(id, revision, attempt \\ 1) do
    job = %Oban.Job{
      id: 1,
      attempt: attempt,
      args: %{"media_file_id" => id, "revision" => revision}
    }

    SubtitleWorker.perform(job, EctoSubtitleRepository, Extractor)
  end
end
