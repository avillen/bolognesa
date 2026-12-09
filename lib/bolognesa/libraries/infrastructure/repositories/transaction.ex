defmodule Bolognesa.Libraries.Infrastructure.Repositories.Transaction do
  @moduledoc """
  Runs a repository operation in one transaction and reports storage failures as `:unavailable`.

  With `:propagate` (the default) a rollback reason is returned as `{:error, reason}`; with
  `:unavailable` every rollback is reported as `{:error, :unavailable}`.
  """
  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Repo

  @spec run((-> result), :propagate | :unavailable) :: result | {:error, term()}
        when result: term()
  def run(operation, rollback \\ :propagate) do
    Availability.run(
      fn ->
        case Repo.transaction(operation) do
          {:ok, result} -> result
          {:error, reason} -> {:error, rollback_reason(rollback, reason)}
        end
      end,
      failures: [:connection, :query, :constraint]
    )
  end

  defp rollback_reason(:propagate, reason), do: reason
  defp rollback_reason(:unavailable, _reason), do: :unavailable
end
