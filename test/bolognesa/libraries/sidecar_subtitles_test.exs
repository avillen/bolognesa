defmodule Bolognesa.Libraries.SidecarSubtitlesTest do
  use Bolognesa.DataCase, async: false
  use Oban.Testing, repo: Bolognesa.Repo

  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.SidecarSubtitleSchema
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewMediaFile
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewSidecarSubtitle
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.InspectionWorker
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoSidecarSubtitleRepository

  @webvtt "WEBVTT\n\n00:01.000 --> 00:02.000\nHola\n"

  defmodule Extractor do
    @moduledoc false
    @behaviour Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor

    @impl true
    def extract(_library, file, [0]) do
      send(self(), {:extracted, file.relative_path, file.size_bytes})
      Process.get(:extraction).()
    end
  end

  setup do
    library =
      %LibrarySchema{}
      |> LibrarySchema.changeset(%{
        name: "Sidecars",
        path: "/sidecars-#{System.unique_integer([:positive])}"
      })
      |> Repo.insert!()

    Process.put(:extraction, fn -> {:ok, %{0 => {:ok, @webvtt}}} end)
    %{library: library}
  end

  test "scans add, keep, replace and remove sidecars without touching the video", %{
    library: library
  } do
    scan(library, [video("dir/film.mkv", [])])
    assert stored() == []
    inspections = length(all_enqueued(worker: InspectionWorker))

    scan(library, [video("dir/film.mkv", [sidecar("film.es.srt", 5)])])
    assert [%{language: "es", forced: false, webvtt: nil} = first] = stored()

    assert [%{queue: "media_inspections", priority: 9} = job] =
             all_enqueued(worker: SubtitleWorker)

    assert job.args == %{"media_file_id" => first.media_file_id, "sidecar_id" => first.id}

    assert :ok = convert(first)
    assert_received {:extracted, "dir/film.es.srt", 5}
    Repo.delete_all(from job in Oban.Job, where: job.id == ^job.id)

    # Unchanged: kept as it is and never converted again.
    scan(library, [video("dir/film.mkv", [sidecar("film.es.srt", 5)])])
    assert [%{webvtt: @webvtt}] = stored()
    assert all_enqueued(worker: SubtitleWorker) == []
    assert :ok = convert(first)
    refute_received {:extracted, _, _}

    # Changed: a new version, whose conversion the old job cannot store.
    scan(library, [video("dir/film.mkv", [sidecar("film.es.srt", 6)])])
    assert [%{webvtt: nil, size_bytes: 6} = second] = stored()
    assert second.id != first.id
    assert [%{args: %{"sidecar_id" => id}}] = all_enqueued(worker: SubtitleWorker)
    assert id == second.id

    assert {:ok, :stale} =
             EctoSidecarSubtitleRepository.store_extraction(
               first.media_file_id,
               {:sidecar, first.id},
               %{0 => {:ok, @webvtt}}
             )

    scan(library, [video("dir/film.mkv", [])])
    assert stored() == []

    assert %{revision: 1} = Repo.get!(MediaFileSchema, first.media_file_id)
    assert length(all_enqueued(worker: InspectionWorker)) == inspections
  end

  test "a repeated scan does not enqueue a pending conversion twice", %{library: library} do
    entries = [video("film.mkv", [sidecar("film.srt", 5)])]
    scan(library, entries)
    scan(library, entries)
    assert [_job] = all_enqueued(worker: SubtitleWorker)
  end

  test "a permanent failure is stored until the sidecar changes", %{library: library} do
    entries = [video("film.mkv", [sidecar("film.srt", 5)])]
    scan(library, entries)
    Process.put(:extraction, fn -> {:error, :invalid_output} end)
    [pending] = stored()
    assert :ok = convert(pending)
    assert [%{webvtt: nil, failure_reason: :invalid_output}] = stored()

    Repo.delete_all(Oban.Job)
    scan(library, entries)
    assert all_enqueued(worker: SubtitleWorker) == []

    scan(library, [video("film.mkv", [sidecar("film.srt", 6)])])
    assert [%{failure_reason: nil}] = stored()
    assert [_job] = all_enqueued(worker: SubtitleWorker)
  end

  test "a transient failure is stored after the last attempt and retried by the next scan", %{
    library: library
  } do
    entries = [video("film.mkv", [sidecar("film.srt", 5)])]
    scan(library, entries)
    Process.put(:extraction, fn -> {:error, :timeout} end)
    [pending] = stored()
    assert {:error, :timeout} = convert(pending, 1)
    assert [%{failure_reason: nil}] = stored()
    assert {:error, :timeout} = convert(pending, 3)
    assert [%{failure_reason: :timeout}] = stored()

    Repo.delete_all(Oban.Job)
    scan(library, entries)
    assert [_job] = all_enqueued(worker: SubtitleWorker)
    Process.put(:extraction, fn -> {:ok, %{0 => {:ok, @webvtt}}} end)
    assert :ok = convert(pending)
    assert [%{webvtt: @webvtt, failure_reason: nil}] = stored()
  end

  test "a batch reads its sidecars in a fixed number of queries", %{library: library} do
    entries = for n <- 1..5, do: video("film#{n}.mkv", [sidecar("film#{n}.srt", 5)])
    scan(library, entries)
    for row <- stored(), do: assert(:ok = convert(row))

    assert sidecar_queries(fn -> scan(library, entries) end) ==
             sidecar_queries(fn -> scan(library, Enum.take(entries, 1)) end)
  end

  defp sidecar_queries(operation) do
    test = self()
    handler = {__MODULE__, make_ref()}

    :ok =
      :telemetry.attach(
        handler,
        [:bolognesa, :repo, :query],
        fn _, _, %{query: query}, _ ->
          if self() == test and query =~ "sidecar_subtitles", do: send(test, :sidecar_query)
        end,
        nil
      )

    operation.()
    :telemetry.detach(handler)
    count_queries(0)
  end

  defp count_queries(count) do
    receive do
      :sidecar_query -> count_queries(count + 1)
    after
      0 -> count
    end
  end

  defp scan(library, entries) do
    {:ok, scan} = EctoScanRepository.request(library.id)
    {:ok, running, _library} = EctoScanRepository.begin_attempt(scan.id, 1)

    assert {:ok, %{files_discovered: count}} =
             EctoScanRepository.save_batch(scan.id, running.generation, entries)

    assert count == length(entries)
    {:ok, _scan} = EctoScanRepository.complete(scan.id, running.generation)
  end

  defp video(path, sidecars) do
    {:ok, entry} =
      NewMediaFile.new(%{
        relative_path: path,
        size_bytes: 5,
        modified_at: ~U[2026-10-03 00:00:00Z],
        sidecars: sidecars
      })

    entry
  end

  defp sidecar(name, size) do
    %NewSidecarSubtitle{
      name: name,
      size_bytes: size,
      modified_at: ~U[2026-10-03 00:00:00Z],
      language: if(name =~ ".es.", do: "es")
    }
  end

  defp stored, do: Repo.all(from(row in SidecarSubtitleSchema, order_by: row.id))

  defp convert(row, attempt \\ 1) do
    job = %Oban.Job{
      id: 1,
      attempt: attempt,
      args: %{"media_file_id" => row.media_file_id, "sidecar_id" => row.id}
    }

    SubtitleWorker.perform(job, EctoSidecarSubtitleRepository, Extractor)
  end
end
