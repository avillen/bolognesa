defmodule Bolognesa.Libraries.ListLibraryStatusesTest do
  use Bolognesa.DataCase, async: false

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Libraries
  alias Bolognesa.Libraries.Domain.ReadModels.Scans.InspectionCounts
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewMediaFile
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository

  @admin %AuthenticatedUser{id: 1, name: "Ada", email: "ada@example.com", role: :admin}
  @member %AuthenticatedUser{id: 2, name: "Joe", email: "joe@example.com", role: :member}

  test "only administrators read statuses" do
    assert {:error, :forbidden} = Libraries.list_library_statuses(@member)
    assert {:error, :forbidden} = Libraries.list_library_statuses(nil)
  end

  test "pairs every library with its own scan status and inspection counts" do
    scanned = library("Scanned")
    idle = library("Idle")
    scan = complete_scan_with_file(scanned)

    assert {:ok, [{first, first_status, first_counts}, {second, second_status, second_counts}]} =
             Libraries.list_library_statuses(@admin)

    assert [first.id, second.id] == [idle.id, scanned.id]
    assert first_status.latest_scan == nil
    assert first_status.last_completed_at == nil
    assert first_counts == %InspectionCounts{}

    assert second_status.library_id == scanned.id
    assert %{id: id, state: :completed, files_discovered: 1} = second_status.latest_scan
    assert id == scan.id
    assert %DateTime{} = second_status.last_completed_at
    assert second_counts.pending == 1
    assert second_counts.uninspected == 0
  end

  test "uses a fixed number of queries however many libraries exist" do
    complete_scan_with_file(library("First"))
    small = count_queries(fn -> Libraries.list_library_statuses(@admin) end)

    for index <- 1..4, do: complete_scan_with_file(library("More #{index}"))
    large = count_queries(fn -> Libraries.list_library_statuses(@admin) end)

    assert large == small
  end

  defp library(name) do
    %LibrarySchema{}
    |> LibrarySchema.changeset(%{
      name: name,
      path: "/statuses-#{System.unique_integer([:positive])}"
    })
    |> Repo.insert!()
  end

  defp complete_scan_with_file(library) do
    {:ok, scan} = EctoScanRepository.request(library.id)
    {:ok, running, _library} = EctoScanRepository.begin_attempt(scan.id, 1)

    {:ok, entry} =
      NewMediaFile.new(%{
        relative_path: "a.mp4",
        size_bytes: 5,
        modified_at: ~U[2026-10-03 00:00:00Z]
      })

    {:ok, _} = EctoScanRepository.save_batch(scan.id, running.generation, [entry])
    {:ok, _} = EctoScanRepository.complete(scan.id, running.generation)
    scan
  end

  defp count_queries(fun) do
    test = self()
    handler = {__MODULE__, make_ref()}

    :ok =
      :telemetry.attach(
        handler,
        [:bolognesa, :repo, :query],
        fn _event, _measurements, _metadata, _config ->
          if self() == test, do: send(test, :query)
        end,
        nil
      )

    try do
      assert {:ok, _} = fun.()
    after
      :telemetry.detach(handler)
    end

    drain_queries(0)
  end

  defp drain_queries(count) do
    receive do
      :query -> drain_queries(count + 1)
    after
      0 -> count
    end
  end
end
