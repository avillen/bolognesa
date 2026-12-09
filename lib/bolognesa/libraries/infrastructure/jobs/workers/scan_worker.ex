defmodule Bolognesa.Libraries.Infrastructure.Jobs.Workers.ScanWorker do
  @moduledoc "Oban boundary that exposes only safe, bounded operational reasons."

  alias Bolognesa.Libraries.Infrastructure.Jobs.Policies.ScanPolicy
  use Oban.Worker, queue: :library_scans, max_attempts: ScanPolicy.max_attempts()

  alias Bolognesa.Infrastructure.Observability.Events
  alias Bolognesa.Libraries.Application.Ports.Repositories.ScanRepository
  alias Bolognesa.Libraries.Application.Ports.Services.FileDiscovery
  alias Bolognesa.Libraries.Application.Ports.Services.LibraryStatusNotifier
  alias Bolognesa.Libraries.Application.UseCases.DiscoverFiles
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository
  alias Bolognesa.Libraries.Infrastructure.Services.LibraryStatusNotifications
  alias Bolognesa.Libraries.Infrastructure.Services.LocalFileDiscovery

  @impl Oban.Worker
  def timeout(_job), do: ScanPolicy.timeout_ms()

  @impl Oban.Worker
  def perform(job), do: perform(job, EctoScanRepository, LocalFileDiscovery)

  @doc "Runs the same safe boundary with explicit port adapters, including controlled integrations."
  @spec perform(
          Oban.Job.t(),
          ScanRepository.adapter(),
          FileDiscovery.adapter(),
          LibraryStatusNotifier.adapter()
        ) ::
          DiscoverFiles.result()
  def perform(job, repository, discovery, notifications \\ LibraryStatusNotifications)

  def perform(
        %Oban.Job{args: %{"scan_id" => id}} = job,
        repository,
        discovery,
        notifications
      )
      when is_integer(id) and id > 0 do
    execute(job, repository, discovery, notifications, Events.started_at())
  end

  def perform(_job, _repository, _discovery, _notifications), do: {:cancel, :unexpected_failure}

  defp execute(job, repository, discovery, notifications, started) do
    %Oban.Job{args: %{"scan_id" => id}, attempt: attempt} = job
    DiscoverFiles.call(id, attempt, repository, discovery, notifications, job.id)
  catch
    _kind, _value ->
      unexpected_failure(
        %{scan_id: job.args["scan_id"], job_id: job.id, attempt: job.attempt},
        started
      )
  end

  defp unexpected_failure(metadata, started) do
    Events.emit(:libraries, :scan, :failed, Map.put(metadata, :reason, :unexpected_failure), %{
      duration_ms: Events.elapsed(started)
    })

    {:error, :unexpected_failure}
  end
end
