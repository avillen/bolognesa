defmodule Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker do
  @moduledoc """
  Oban boundary that extracts the subtitles of a file revision or a sidecar and exposes only
  safe reasons.
  """

  alias Bolognesa.Libraries.Infrastructure.Jobs.Policies.SubtitlePolicy

  # A pending job for the same revision or sidecar already covers a repeated inspection or scan.
  use Oban.Worker,
    # Shares the inspection queue so one tool reads the disk at a time; 9 is Oban's lowest
    # priority, so every waiting inspection (priority 0) goes first.
    queue: :media_inspections,
    priority: 9,
    max_attempts: SubtitlePolicy.max_attempts(),
    unique: [period: :infinity, states: :incomplete]

  alias Bolognesa.Infrastructure.Observability.Events
  alias Bolognesa.Libraries.Application.Ports.Repositories.SubtitleRepository
  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Application.UseCases.ExtractSubtitles
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoSidecarSubtitleRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoSubtitleRepository
  alias Bolognesa.Libraries.Infrastructure.Services.FfmpegSidecarExtractor
  alias Bolognesa.Libraries.Infrastructure.Services.FfmpegSubtitleExtractor

  @impl Oban.Worker
  def timeout(_job), do: SubtitlePolicy.timeout_ms()

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"sidecar_id" => _id}} = job),
    do: perform(job, EctoSidecarSubtitleRepository, FfmpegSidecarExtractor)

  def perform(job), do: perform(job, EctoSubtitleRepository, FfmpegSubtitleExtractor)

  @spec perform(Oban.Job.t(), SubtitleRepository.adapter(), SubtitleExtractor.adapter()) ::
          ExtractSubtitles.result()
          | {:error, :unexpected_failure}
          | {:cancel, :unexpected_failure}
  def perform(
        %Oban.Job{args: %{"media_file_id" => id, "sidecar_id" => sidecar_id}} = job,
        repository,
        extractor
      )
      when is_integer(id) and id > 0 and is_integer(sidecar_id) and sidecar_id > 0,
      do: extract(job, id, {:sidecar, sidecar_id}, repository, extractor)

  def perform(
        %Oban.Job{args: %{"media_file_id" => id, "revision" => revision}} = job,
        repository,
        extractor
      )
      when is_integer(id) and id > 0 and is_integer(revision) and revision > 0,
      do: extract(job, id, revision, repository, extractor)

  def perform(_job, _repository, _extractor), do: {:cancel, :unexpected_failure}

  defp extract(job, file_id, version, repository, extractor) do
    started = Events.started_at()

    try do
      ExtractSubtitles.call(file_id, version, job.attempt, repository, extractor, job.id)
    catch
      _kind, _value -> unexpected_failure(job, started)
    end
  end

  defp unexpected_failure(job, started) do
    version =
      case job.args do
        %{"sidecar_id" => id} -> %{sidecar_id: id}
        %{"revision" => revision} -> %{revision: revision}
      end

    Events.emit(
      :libraries,
      :subtitles,
      :failed,
      Map.merge(version, %{
        file_id: job.args["media_file_id"],
        job_id: job.id,
        attempt: job.attempt,
        reason: :unexpected_failure
      }),
      %{duration_ms: Events.elapsed(started)}
    )

    {:error, :unexpected_failure}
  end
end
