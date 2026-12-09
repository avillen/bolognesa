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

  @spec max_attempts() :: pos_integer()
  def max_attempts, do: 3
end
