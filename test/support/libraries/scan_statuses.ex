defmodule Bolognesa.Libraries.Support.ScanStatuses do
  @moduledoc false
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.ReadModels.Scans.ScanStatus
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository

  @spec fetch(Library.id()) :: {:ok, ScanStatus.t()} | {:error, :unavailable}
  def fetch(library_id) do
    with {:ok, statuses} <- EctoScanRepository.fetch_statuses([library_id]) do
      {:ok, Map.fetch!(statuses, library_id)}
    end
  end
end
