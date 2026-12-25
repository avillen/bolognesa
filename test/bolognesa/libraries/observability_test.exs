defmodule Bolognesa.Libraries.ObservabilityTest do
  use ExUnit.Case, async: false

  alias Bolognesa.Libraries.Application.UseCases.DiscoverFiles
  alias Bolognesa.Libraries.Application.UseCases.ExtractSubtitles
  alias Bolognesa.Libraries.Application.UseCases.InspectMediaFile
  alias Bolognesa.Libraries.Application.UseCases.ReconcileLibraryJobs

  alias Bolognesa.Libraries.Domain.ReadModels.ReconciliationResult
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.InspectionWorker
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker
  alias Bolognesa.Libraries.Infrastructure.Services.LibraryStatusNotifications

  defmodule Repository do
    def begin_inspection(_, _, _),
      do: Process.get(:admission, {:ok, %{id: 11, library_id: 17, revision: 2}, %{id: 17}})

    def complete_inspection(_, _, _), do: Process.get(:completion, :ok)
    def fail_inspection(_, _, _), do: Process.get(:completion, :ok)
    def reconcile_jobs(_), do: Process.get(:recovery, %ReconciliationResult{})
    def begin_attempt(_, _), do: Process.get(:admission, {:ok, :terminal})

    def begin_extraction(_, _),
      do: Process.get(:admission, {:ok, %{id: 11}, %{id: 17}, [2, 4]})

    def store_extraction(_, _, _), do: Process.get(:completion, :ok)
  end

  defmodule Extractor do
    def extract(_, _, _), do: Process.get(:extraction, {:ok, %{2 => {:ok, "WEBVTT"}}})
  end

  defmodule Probe do
    def inspect(_, _), do: Process.get(:probe, {:ok, :technical})
  end

  defmodule Notifications do
    def notify(_), do: :ok
    def notify_inspection(_, _), do: :ok
  end

  setup do
    owner = self()
    handler = {__MODULE__, make_ref()}

    events =
      for resource <- [:scan, :inspection, :subtitles, :reconciliation],
          outcome <- [:started, :completed, :stale, :failed, :retryable, :recovered],
          do: [:bolognesa, :libraries, resource, outcome]

    :ok =
      :telemetry.attach_many(
        handler,
        events,
        fn event, measurements, metadata, _ ->
          send(owner, {:event, event, measurements, metadata})
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  test "inspection outcomes retain correlation and exclude the request token" do
    assert :ok = inspect_file()

    assert_receive {:event, [:bolognesa, :libraries, :inspection, :started], _,
                    %{file_id: 11, library_id: 17, job_id: 23, attempt: 1}}

    assert_receive {:event, [:bolognesa, :libraries, :inspection, :completed],
                    %{duration_ms: duration}, metadata}

    assert duration >= 0
    assert metadata.file_id == 11
    refute inspect(metadata) =~ "private-token"
  end

  test "subtitle extraction outcomes carry the file revision and only safe reasons" do
    assert :ok = ExtractSubtitles.call(11, 2, 1, Repository, Extractor, 23)

    assert_receive {:event, [:bolognesa, :libraries, :subtitles, :started], _,
                    %{file_id: 11, library_id: 17, revision: 2, job_id: 23, attempt: 1}}

    assert_receive {:event, [:bolognesa, :libraries, :subtitles, :completed],
                    %{duration_ms: duration}, %{file_id: 11, revision: 2}}

    assert duration >= 0

    Process.put(:extraction, {:error, :timeout})
    assert {:error, :timeout} = ExtractSubtitles.call(11, 2, 1, Repository, Extractor, 23)

    assert_receive {:event, [:bolognesa, :libraries, :subtitles, :retryable], _,
                    %{reason: :timeout}}

    assert {:error, :timeout} = ExtractSubtitles.call(11, 2, 3, Repository, Extractor, 23)

    assert_receive {:event, [:bolognesa, :libraries, :subtitles, :failed], _,
                    %{reason: :timeout, attempt: 3}}

    Process.put(:admission, {:ok, :stale})
    assert :ok = ExtractSubtitles.call(11, 2, 1, Repository, Extractor, 23)

    assert_receive {:event, [:bolognesa, :libraries, :subtitles, :stale], _,
                    %{reason: :stale_attempt}}
  end

  test "sidecar outcomes carry the sidecar instead of a revision" do
    assert :ok = ExtractSubtitles.call(11, {:sidecar, 5}, 1, Repository, Extractor, 23)

    assert_receive {:event, [:bolognesa, :libraries, :subtitles, :completed], _,
                    %{file_id: 11, sidecar_id: 5, job_id: 23} = metadata}

    refute Map.has_key?(metadata, :revision)

    # Without adapters the use case raises.
    job = %Oban.Job{id: 23, attempt: 1, args: %{"media_file_id" => 11, "sidecar_id" => 5}}
    assert {:error, :unexpected_failure} = SubtitleWorker.perform(job, nil, nil)

    assert_receive {:event, [:bolognesa, :libraries, :subtitles, :failed], _,
                    %{file_id: 11, sidecar_id: 5, reason: :unexpected_failure} = metadata}

    refute Map.has_key?(metadata, :revision)
  end

  test "stale completion does not announce success" do
    Process.put(:completion, {:ok, :stale})
    assert :ok = inspect_file()

    assert_receive {:event, [:bolognesa, :libraries, :inspection, :stale], _,
                    %{reason: :stale_attempt}}

    refute_receive {:event, [:bolognesa, :libraries, :inspection, :completed], _, _}
  end

  test "retryable attempt differs from persisted terminal failure" do
    Process.put(:probe, {:error, :timeout})
    assert {:error, :timeout} = inspect_file()

    assert_receive {:event, [:bolognesa, :libraries, :inspection, :retryable], _,
                    %{reason: :timeout, attempt: 1}}

    assert {:error, :timeout} = inspect_file(3)

    assert_receive {:event, [:bolognesa, :libraries, :inspection, :failed], _,
                    %{reason: :timeout, attempt: 3}}
  end

  test "failed terminal persistence emits retryable storage failure" do
    Process.put(:probe, {:error, :unreadable})
    Process.put(:completion, {:error, :unavailable})
    assert {:error, :storage_unavailable} = inspect_file()

    assert_receive {:event, [:bolognesa, :libraries, :inspection, :retryable], _,
                    %{reason: :storage_unavailable}}

    refute_receive {:event, [:bolognesa, :libraries, :inspection, :failed], _, _}
  end

  test "probe failure stage is retained on exactly one outcome" do
    Process.put(:probe, {:error, :unreadable, :ffprobe})
    assert :ok = inspect_file()
    assert_receive {:event, [:bolognesa, :libraries, :inspection, :started], _, _}

    assert_receive {:event, [:bolognesa, :libraries, :inspection, :failed], _,
                    %{reason: :unreadable, failure_stage: :ffprobe}}

    refute_receive {:event, _, _, _}
  end

  test "escaped private exceptions have one safe correlated worker observation" do
    job = %Oban.Job{
      id: 23,
      attempt: 2,
      args: %{"media_file_id" => 11, "token" => "private-token"}
    }

    Process.put(:admission, :raise_private)

    assert {:error, :unexpected_failure} =
             InspectionWorker.perform(
               job,
               Repository,
               Probe,
               Notifications
             )

    assert_receive {:event, [:bolognesa, :libraries, :inspection, :failed], _,
                    %{file_id: 11, job_id: 23, attempt: 2, reason: :unexpected_failure} = metadata}

    refute inspect(metadata) =~ "private"
    refute_receive {:event, _, _, _}
  end

  test "notification degradation is emitted once with safe library correlation" do
    owner = self()
    handler = {__MODULE__, :notification, make_ref()}

    :ok =
      :telemetry.attach(
        handler,
        [:bolognesa, :libraries, :notification, :degraded],
        fn event, measurements, metadata, _ ->
          send(owner, {:event, event, measurements, metadata})
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)

    assert :ok =
             LibraryStatusNotifications.notify(17,
               pubsub: :UnavailableObservabilityPubSub
             )

    assert_receive {:event, [:bolognesa, :libraries, :notification, :degraded], %{count: 1},
                    %{library_id: 17, reason: :notification_unavailable}}

    refute_receive {:event, _, _, _}
  end

  test "terminal scan replay is stale rather than another success" do
    assert :ok = DiscoverFiles.call(13, 2, Repository, nil, Notifications)

    assert_receive {:event, [:bolognesa, :libraries, :scan, :stale], _,
                    %{scan_id: 13, attempt: 2}}

    refute_receive {:event, [:bolognesa, :libraries, :scan, :completed], _, _}
  end

  for operation <- [:scan, :inspection] do
    test "#{operation} partial recovery reports committed libraries independently from failure and idle polls" do
      Process.put(:recovery, %ReconciliationResult{
        changed_library_ids: [17, 17, 19],
        error: :unavailable
      })

      assert {:error, :unavailable} =
               ReconcileLibraryJobs.call(
                 unquote(operation),
                 DateTime.utc_now(),
                 Repository,
                 Notifications
               )

      assert_receive {:event, [:bolognesa, :libraries, :reconciliation, :recovered],
                      %{changed_library_count: 2}, %{operation: unquote(operation)}}

      assert_receive {:event, [:bolognesa, :libraries, :reconciliation, :retryable],
                      %{changed_library_count: 2},
                      %{operation: unquote(operation), reason: :storage_unavailable}}

      Process.put(:recovery, %ReconciliationResult{})

      assert :ok =
               ReconcileLibraryJobs.call(
                 unquote(operation),
                 DateTime.utc_now(),
                 Repository,
                 Notifications
               )

      refute_receive {:event, _, _, _}
    end
  end

  defp inspect_file(attempt \\ 1),
    do: InspectMediaFile.call(11, "private-token", attempt, Repository, Probe, Notifications, 23)
end
