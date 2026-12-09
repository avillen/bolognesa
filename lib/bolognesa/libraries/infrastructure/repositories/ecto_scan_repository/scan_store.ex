defmodule Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository.ScanStore do
  @moduledoc "Locked reads and saves of one scan row, rolling the enclosing transaction back on failure."
  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.ScanSchema
  alias Bolognesa.Libraries.Domain.Entities.Scan
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository.ScanMapper
  alias Bolognesa.Repo

  @spec locked(Scan.id(), atom()) :: ScanSchema.t()
  def locked(scan_id, missing_reason) do
    case Repo.one(from scan in ScanSchema, where: scan.id == ^scan_id, lock: "FOR UPDATE") do
      nil -> Repo.rollback(missing_reason)
      scan -> scan
    end
  end

  @spec save(ScanSchema.t(), Scan.t()) :: Scan.t()
  def save(schema, scan) do
    attrs =
      Map.take(scan, [
        :state,
        :generation,
        :attempt,
        :files_discovered,
        :failure_reason,
        :started_at,
        :attempt_started_at,
        :finished_at,
        :updated_at
      ])

    case Repo.update(ScanSchema.changeset(schema, attrs)) do
      {:ok, stored} -> ScanMapper.to_scan(stored)
      {:error, _changeset} -> Repo.rollback(:unavailable)
    end
  end
end
