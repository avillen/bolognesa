defmodule BolognesaWeb.Series.Review.Suggestion do
  @moduledoc """
  What the open file is filled with: its current episodes or, without them, the filename
  suggestion. Derived on each use, so it follows the file's latest saved data.
  """

  @type t :: %{
          title: String.t(),
          season_number: non_neg_integer() | nil,
          episode_numbers: [pos_integer()]
        }

  @spec of(Bolognesa.Series.Application.Dto.SeriesReviewItem.t() | nil) :: t() | nil
  def of(nil), do: nil
  def of(%{episode_numbers: []} = item), do: item.suggestion

  def of(item),
    do: %{
      title: item.series_title,
      season_number: item.season_number,
      episode_numbers: item.episode_numbers
    }
end
