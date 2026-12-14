defmodule Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker do
  @moduledoc "Oban boundary that extracts one subtitle track and exposes only safe failure reasons."

  alias Bolognesa.Libraries.Application.UseCases.ExtractSubtitle

  # A pending job for the same track already covers a repeated inspection of the revision.
  use Oban.Worker,
    queue: :subtitle_extractions,
    max_attempts: ExtractSubtitle.max_attempts(),
    unique: [period: :infinity, states: :incomplete]

  alias Bolognesa.Infrastructure.Observability.Events
  alias Bolognesa.Libraries.Application.Ports.Repositories.SubtitleRepository
  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoSubtitleRepository
  alias Bolognesa.Libraries.Infrastructure.Services.FfmpegSubtitleExtractor

  @impl Oban.Worker
  def perform(job), do: perform(job, EctoSubtitleRepository, FfmpegSubtitleExtractor)

  @spec perform(Oban.Job.t(), SubtitleRepository.adapter(), SubtitleExtractor.adapter()) ::
          ExtractSubtitle.result()
          | {:error, :unexpected_failure}
          | {:cancel, :unexpected_failure}
  def perform(
        %Oban.Job{
          args: %{"media_file_id" => id, "revision" => revision, "stream_index" => index}
        } = job,
        repository,
        extractor
      )
      when is_integer(id) and id > 0 and is_integer(revision) and revision > 0 and
             is_integer(index) and index >= 0 do
    started = Events.started_at()

    try do
      ExtractSubtitle.call(id, revision, index, job.attempt, repository, extractor, job.id)
    catch
      _kind, _value -> unexpected_failure(job, started)
    end
  end

  def perform(_job, _repository, _extractor), do: {:cancel, :unexpected_failure}

  defp unexpected_failure(job, started) do
    Events.emit(
      :libraries,
      :subtitles,
      :failed,
      %{
        file_id: job.args["media_file_id"],
        revision: job.args["revision"],
        job_id: job.id,
        attempt: job.attempt,
        reason: :unexpected_failure
      },
      %{duration_ms: Events.elapsed(started)}
    )

    {:error, :unexpected_failure}
  end
end
