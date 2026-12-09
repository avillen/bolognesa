defmodule Bolognesa.Libraries.Domain.Entities.Inspection do
  @moduledoc "Rules for requesting and recording technical media inspection."

  @type reason ::
          :source_changed
          | :source_inaccessible
          | :unsafe_entry
          | :unreadable
          | :unsupported
          | :timeout
          | :tool_unavailable
          | :invalid_output
          | :storage_unavailable
          | :attempts_exhausted
          | :unexpected_failure

  @type state :: :pending | :running | :succeeded | :failed

  @refresh_interval_ms 30_000

  @spec max_attempts() :: pos_integer()
  def max_attempts, do: 3

  @doc "A finished inspection cannot be refreshed again until a short interval has passed."
  @spec refresh_limited?(state(), updated_at :: DateTime.t(), now :: DateTime.t()) :: boolean()
  def refresh_limited?(state, updated_at, now) when state in [:succeeded, :failed],
    do: DateTime.diff(now, updated_at, :millisecond) < @refresh_interval_ms

  def refresh_limited?(_state, _updated_at, _now), do: false
end
