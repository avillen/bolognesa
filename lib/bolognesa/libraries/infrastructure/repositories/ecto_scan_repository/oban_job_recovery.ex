defmodule Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository.ObanJobRecovery do
  @moduledoc "Reconciles scan state against its linked jobs."
  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.ScanSchema
  alias Bolognesa.Libraries.Domain.Entities.Scan
  alias Bolognesa.Libraries.Domain.ReadModels.ReconciliationResult
  alias Bolognesa.Libraries.Infrastructure.Jobs.Policies.ScanPolicy
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository.ScanMapper
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository.ScanStore
  alias Bolognesa.Libraries.Infrastructure.Repositories.Transaction
  alias Bolognesa.Repo

  @spec reconcile(DateTime.t()) :: ReconciliationResult.t()
  def reconcile(now) do
    Availability.run(
      fn ->
        cutoff = DateTime.add(now, -ScanPolicy.timeout_ms(), :millisecond)

        candidates =
          Repo.all(
            from scan in ScanSchema,
              left_join: job in Oban.Job,
              on: job.id == scan.job_id,
              where: scan.state in [:queued, :running, :retrying],
              where:
                is_nil(job.id) or
                  job.state in ["retryable", "discarded", "cancelled", "completed"],
              where:
                scan.state != :running or is_nil(scan.attempt_started_at) or
                  scan.attempt_started_at <= ^cutoff,
              where:
                not (scan.state == :retrying and not is_nil(job.id) and job.state == "retryable"),
              order_by: scan.id,
              limit: 100,
              select: scan.id
          )

        Enum.reduce_while(candidates, %ReconciliationResult{}, &reconcile_id(&1, &2, now))
      end,
      unavailable: %ReconciliationResult{error: :unavailable}
    )
  end

  defp reconcile_id(id, result, now) do
    reconcile_result(
      Transaction.run(fn -> reconcile_locked(ScanStore.locked(id, :not_found), now) end),
      result
    )
  end

  defp reconcile_locked(%ScanSchema{state: state}, _now) when state in [:completed, :failed],
    do: {:ok, []}

  defp reconcile_locked(scan, now) do
    if attempt_within_budget?(scan, now),
      do: {:ok, []},
      else: reconcile_job(scan, reconciliation_job(scan.job_id), now)
  end

  defp reconciliation_job(nil), do: nil
  defp reconciliation_job(id), do: Repo.get(Oban.Job, id)

  defp attempt_within_budget?(
         %ScanSchema{state: :running, attempt_started_at: %DateTime{} = started},
         now
       ),
       do: DateTime.diff(now, started, :millisecond) < ScanPolicy.timeout_ms()

  defp attempt_within_budget?(_scan, _now), do: false

  defp reconcile_job(scan, nil, now),
    do: reconcile_transition(scan, :failed, :unexpected_failure, now)

  defp reconcile_job(scan, %{state: "discarded"}, now),
    do: reconcile_transition(scan, :failed, :attempts_exhausted, now)

  defp reconcile_job(scan, %{state: state}, now) when state in ["cancelled", "completed"],
    do: reconcile_transition(scan, :failed, :unexpected_failure, now)

  defp reconcile_job(%ScanSchema{state: :retrying}, %{state: "retryable"}, _now),
    do: {:ok, []}

  defp reconcile_job(scan, %{state: "retryable"}, now),
    do: reconcile_transition(scan, :retrying, :unexpected_failure, now)

  defp reconcile_job(_scan, _job, _now), do: {:ok, []}

  defp reconcile_transition(scan, state, fallback, now) do
    reason = scan.failure_reason || fallback

    case Scan.transition(ScanMapper.to_scan(scan), state, reason, now) do
      {:ok, transitioned} ->
        _stored = ScanStore.save(scan, transitioned)
        {:ok, [scan.library_id]}

      _ ->
        Repo.rollback(:unavailable)
    end
  end

  defp reconcile_result({:ok, library_ids}, result),
    do: {:cont, ReconciliationResult.add_changes(result, library_ids)}

  defp reconcile_result({:error, :not_found}, result), do: {:cont, result}
  defp reconcile_result({:error, _reason}, result), do: {:halt, %{result | error: :unavailable}}
end
