defmodule Bolognesa.Libraries.Application.UseCases.StartScheduledScans do
  @moduledoc "Requests a normal scan of every library on behalf of the scheduler."
  alias Bolognesa.Infrastructure.Observability.Events
  alias Bolognesa.Libraries.Application.Ports.Repositories.LibraryRepository
  alias Bolognesa.Libraries.Application.Ports.Repositories.ScanRepository
  alias Bolognesa.Libraries.Application.Ports.Services.LibraryStatusNotifier
  alias Bolognesa.Libraries.Application.UseCases.StartScan
  alias Bolognesa.Libraries.Domain.Entities.Library

  @spec call(
          LibraryRepository.adapter(),
          ScanRepository.adapter(),
          LibraryStatusNotifier.adapter()
        ) :: :ok | {:error, :unavailable}
  def call(libraries, scans, notifications) do
    case libraries.list_libraries() do
      {:ok, found} ->
        results = Enum.map(found, &request(&1, scans, notifications))
        if :unavailable in results, do: {:error, :unavailable}, else: :ok

      {:error, :unavailable} = error ->
        Events.emit_storage_unavailable(:libraries, :scan, :retryable, %{operation: :request})
        error
    end
  end

  defp request(%Library{id: id}, scans, notifications) do
    case StartScan.request(id, scans, notifications) do
      {:ok, _scan} ->
        :ok

      {:error, :scan_in_progress} ->
        Events.emit(:libraries, :scan, :skipped, %{library_id: id, reason: :scan_in_progress})

      # Deleted after it was listed.
      {:error, :not_found} ->
        :ok

      {:error, :unavailable} ->
        :unavailable
    end
  end
end
