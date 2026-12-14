defmodule Bolognesa.Libraries.Infrastructure.Jobs.Oban.ObanSubtitleJob do
  @moduledoc "Inserts a subtitle extraction job within the caller's transaction."

  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.SubtitleWorker
  alias Bolognesa.Repo

  @spec insert!(pos_integer(), pos_integer(), non_neg_integer()) :: Oban.Job.t()
  def insert!(file_id, revision, stream_index) do
    args = %{media_file_id: file_id, revision: revision, stream_index: stream_index}

    case Oban.insert(SubtitleWorker.new(args)) do
      {:ok, job} -> job
      {:error, _changeset} -> Repo.rollback(:unavailable)
    end
  end
end
