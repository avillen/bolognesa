defmodule Bolognesa.Libraries.Domain.ValueObjects.Files.NewSidecarSubtitle do
  @moduledoc "A subtitle file observed next to a video, before inventory persistence."

  @type t :: %__MODULE__{
          name: binary(),
          size_bytes: non_neg_integer(),
          modified_at: DateTime.t(),
          language: String.t() | nil,
          forced?: boolean()
        }

  @enforce_keys [:name, :size_bytes, :modified_at]
  defstruct [:name, :size_bytes, :modified_at, :language, forced?: false]
end
