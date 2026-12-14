defmodule Bolognesa.Libraries.StartScheduledScansTest do
  use Bolognesa.DataCase, async: false
  use Oban.Testing, repo: Bolognesa.Repo

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.Persistence.ScanSchema
  alias Bolognesa.Libraries
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.ScheduledScanWorker

  @admin %AuthenticatedUser{id: 1, name: "Ada", email: "ada@example.com", role: :admin}

  setup do
    handler = {__MODULE__, make_ref()}

    :ok =
      :telemetry.attach(
        handler,
        [:bolognesa, :libraries, :scan, :skipped],
        fn _event, _measurements, metadata, owner -> send(owner, {:skipped, metadata}) end,
        self()
      )

    on_exit(fn -> :telemetry.detach(handler) end)
    root = Application.fetch_env!(:bolognesa, :library_roots) |> hd()

    libraries =
      for name <- ["Movies", "More movies"] do
        path = Path.join(root, "scheduled-#{System.unique_integer([:positive])}")
        File.mkdir_p!(path)
        on_exit(fn -> File.rm_rf!(path) end)

        {:ok, library} =
          Libraries.create_library(@admin, %{name: name, path: path, content_type: :movie})

        library
      end

    %{libraries: libraries}
  end

  test "the scheduled job requests a normal scan for every library", %{libraries: libraries} do
    assert :ok = perform_job(ScheduledScanWorker, %{})

    scans = Repo.all(ScanSchema)
    assert Enum.sort(Enum.map(scans, & &1.library_id)) == Enum.sort(Enum.map(libraries, & &1.id))
    refute Enum.any?(scans, & &1.force_inspection)
    assert length(all_enqueued(queue: "library_scans")) == 2
    refute_receive {:skipped, _}
  end

  test "skips a library already being scanned and scans the others",
       %{libraries: [busy, idle]} do
    {:ok, _scan} = Libraries.start_scan(@admin, busy.id)

    assert :ok = Libraries.start_scheduled_scans()

    busy_id = busy.id
    assert_receive {:skipped, %{library_id: ^busy_id, reason: :scan_in_progress}}
    ids = Repo.all(from scan in ScanSchema, select: scan.library_id)
    assert Enum.sort(ids) == Enum.sort([busy.id, idle.id])
  end
end
