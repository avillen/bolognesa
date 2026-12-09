defmodule Bolognesa.Series.Domain.ReadModels.ReviewEpisode do
  @moduledoc "Episode reference owned by identification review."

  @type t :: %__MODULE__{
          id: pos_integer(),
          number: pos_integer(),
          season_number: non_neg_integer(),
          series_title: String.t()
        }

  defstruct [:id, :number, :season_number, :series_title]
end
