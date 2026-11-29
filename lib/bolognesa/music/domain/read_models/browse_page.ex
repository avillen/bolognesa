defmodule Bolognesa.Music.Domain.ReadModels.BrowsePage do
  @moduledoc "Bounded local music browsing projection; `has_next?` replaces an exact count."

  @type t :: %__MODULE__{
          items: [Bolognesa.Music.Domain.ReadModels.BrowseItem.t()],
          has_next?: boolean(),
          page: pos_integer(),
          page_size: pos_integer(),
          heading: String.t() | nil
        }

  @enforce_keys [:page_size]
  defstruct [:items, :page, :page_size, :heading, has_next?: false]
end
