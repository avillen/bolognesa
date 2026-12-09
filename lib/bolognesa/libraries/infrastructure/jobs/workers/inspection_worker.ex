defmodule Bolognesa.Libraries.Infrastructure.Jobs.Workers.InspectionWorker do
  @moduledoc "Oban boundary that exposes only safe inspection failure reasons."

  alias Bolognesa.Libraries.Infrastructure.Jobs.Policies.InspectionPolicy
  use Oban.Worker, queue: :media_inspections, max_attempts: InspectionPolicy.max_attempts()

  alias Bolognesa.Infrastructure.Observability.Events

  alias Bolognesa.Libraries.Application.Ports.Repositories.InspectionRepository
  alias Bolognesa.Libraries.Application.Ports.Services.LibraryStatusNotifier
  alias Bolognesa.Libraries.Application.Ports.Services.MediaProbe
  alias Bolognesa.Libraries.Application.UseCases.InspectMediaFile
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoInspectionRepository
  alias Bolognesa.Libraries.Infrastructure.Services.FfprobeMediaProbe
  alias Bolognesa.Libraries.Infrastructure.Services.LibraryStatusNotifications

  @impl Oban.Worker
  def timeout(_job), do: InspectionPolicy.timeout_ms()

  @impl Oban.Worker
  def perform(job) do
    probe = Application.get_env(:bolognesa, :media_probe_adapter, FfprobeMediaProbe)
    perform(job, EctoInspectionRepository, probe)
  end

  @spec perform(
          Oban.Job.t(),
          InspectionRepository.adapter(),
          MediaProbe.adapter(),
          LibraryStatusNotifier.adapter()
        ) :: InspectMediaFile.result() | {:cancel, :unexpected_failure}
  def perform(job, repository, probe, notifications \\ LibraryStatusNotifications)

  def perform(
        %Oban.Job{args: %{"media_file_id" => id, "token" => token}} = job,
        repository,
        probe,
        notifications
      )
      when is_integer(id) and id > 0 and is_binary(token) do
    execute(job, repository, probe, notifications, Events.started_at())
  end

  def perform(_job, _repository, _probe, _notifications), do: {:cancel, :unexpected_failure}

  defp execute(job, repository, probe, notifications, started) do
    %Oban.Job{args: %{"media_file_id" => id, "token" => token}, attempt: attempt} = job
    InspectMediaFile.call(id, token, attempt, repository, probe, notifications, job.id)
  catch
    _kind, _value -> unexpected_failure(job, started)
  end

  defp unexpected_failure(job, started) do
    Events.emit(
      :libraries,
      :inspection,
      :failed,
      %{
        file_id: job.args["media_file_id"],
        job_id: job.id,
        attempt: job.attempt,
        reason: :unexpected_failure
      },
      %{duration_ms: Events.elapsed(started)}
    )

    {:error, :unexpected_failure}
  end
end
