defmodule Bolognesa.Infrastructure.Persistence.Availability do
  @moduledoc """
  Runs a persistence operation and reports the storage failures it names as unavailable.

  Each adapter names the failures it reports, so a caller that does not expect constraint or
  changeset exceptions still lets them raise. Unlisted exceptions are reraised unchanged.
  """

  @typedoc "A storage failure: lost connection, query error, constraint or invalid changeset."
  @type failure :: :connection | :query | :constraint | :invalid_changeset

  @typedoc "Defaults: `failures: [:connection, :query]`, `unavailable: {:error, :unavailable}`."
  @type option :: {:failures, [failure()]} | {:unavailable, term()}

  @exceptions %{
    connection: DBConnection.ConnectionError,
    query: Postgrex.Error,
    constraint: Ecto.ConstraintError,
    invalid_changeset: Ecto.InvalidChangesetError
  }

  @spec run((-> result), [option()]) :: result | term() when result: term()
  def run(operation, options \\ []) do
    operation.()
  rescue
    exception ->
      if reported?(exception, Keyword.get(options, :failures, [:connection, :query])),
        do: Keyword.get(options, :unavailable, {:error, :unavailable}),
        else: reraise(exception, __STACKTRACE__)
  end

  defp reported?(exception, failures),
    do: Enum.any?(failures, &is_struct(exception, Map.fetch!(@exceptions, &1)))
end
