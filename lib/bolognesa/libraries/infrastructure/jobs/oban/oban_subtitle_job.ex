defmodule Bolognesa.Libraries.Infrastructure.Jobs.Oban.ObanSubtitleJob do
  @moduledoc "Inserts a file revision's subtitle extraction job within the caller's transaction."

  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker
  alias Bolognesa.Repo

  @spec insert!(pos_integer(), pos_integer()) :: Oban.Job.t()
  def insert!(file_id, revision) do
    case Oban.insert(SubtitleWorker.new(%{media_file_id: file_id, revision: revision})) do
      {:ok, job} -> job
      {:error, _changeset} -> Repo.rollback(:unavailable)
    end
  end
end
