defmodule Bolognesa.Libraries.Domain.ReadModels.ReconciliationResult do
  @moduledoc "Confirmed changes retained even when a later recovery transaction fails."

  alias Bolognesa.Libraries.Domain.Entities.Library

  @type t :: %__MODULE__{
          changed_library_ids: [Library.id()],
          error: nil | :unavailable
        }

  defstruct changed_library_ids: [], error: nil

  @spec add_changes(t(), [Library.id()]) :: t()
  def add_changes(%__MODULE__{} = result, library_ids),
    do: %{result | changed_library_ids: library_ids ++ result.changed_library_ids}
end
