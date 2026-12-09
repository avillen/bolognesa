defmodule Bolognesa.Libraries.Application.Ports.Repositories.ScanRepository do
  @moduledoc "Durable scan requests, generation-protected inventory writes and recovery."
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.Scan
  alias Bolognesa.Libraries.Domain.ReadModels.ReconciliationResult
  alias Bolognesa.Libraries.Domain.ReadModels.Scans.ScanStatus
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewMediaFile

  @type adapter :: module()

  @callback request(Library.id(), force_inspection? :: boolean()) ::
              {:ok, Scan.t()} | {:error, :not_found | :scan_in_progress | :unavailable}
  @callback fetch_status(Library.id()) ::
              {:ok, ScanStatus.t()} | {:error, :not_found | :unavailable}
  @callback fetch_statuses([Library.id()]) ::
              {:ok, %{Library.id() => ScanStatus.t()}} | {:error, :unavailable}
  @callback begin_attempt(Scan.id(), pos_integer()) ::
              {:ok, Scan.t(), Library.t()}
              | {:ok, :terminal}
              | {:error, :not_found | :unavailable}
  @callback save_batch(Scan.id(), Scan.generation(), [NewMediaFile.t()]) ::
              {:ok, Scan.t()} | {:error, :stale_attempt | :unavailable}
  @callback complete(Scan.id(), Scan.generation()) ::
              {:ok, Scan.t()} | {:error, :stale_attempt | :unavailable}
  @callback fail(Scan.id(), Scan.generation(), Scan.reason(), :retrying | :failed) ::
              :ok | {:error, :stale_attempt | :unavailable}
  @callback reconcile_jobs(DateTime.t()) :: ReconciliationResult.t()
end
