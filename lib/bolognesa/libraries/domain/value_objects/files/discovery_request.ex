defmodule Bolognesa.Libraries.Domain.ValueObjects.Files.DiscoveryRequest do
  @moduledoc "Typed source and media policy for a read-only discovery walk."
  alias Bolognesa.Libraries.Domain.Entities.Library

  @type t :: %__MODULE__{
          path: String.t(),
          content_type: Library.content_type()
        }

  defstruct [:path, :content_type]

  @spec from_library(Library.t()) :: t()
  def from_library(%Library{path: path, content_type: type}),
    do: %__MODULE__{path: path, content_type: type}
end
