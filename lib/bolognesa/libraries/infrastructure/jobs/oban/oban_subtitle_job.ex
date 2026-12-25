defmodule Bolognesa.Libraries.Infrastructure.Jobs.Oban.ObanSubtitleJob do
  @moduledoc "Inserts the subtitle job of a file revision or a sidecar within the caller's transaction."

  alias Bolognesa.Libraries.Application.Ports.Repositories.SubtitleRepository
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker
  alias Bolognesa.Repo

  @spec insert!(pos_integer(), SubtitleRepository.version()) :: Oban.Job.t()
  def insert!(file_id, {:sidecar, id}), do: insert!(%{media_file_id: file_id, sidecar_id: id})
  def insert!(file_id, revision), do: insert!(%{media_file_id: file_id, revision: revision})

  defp insert!(args) do
    case Oban.insert(SubtitleWorker.new(args)) do
      {:ok, job} -> job
      {:error, _changeset} -> Repo.rollback(:unavailable)
    end
  end
end
