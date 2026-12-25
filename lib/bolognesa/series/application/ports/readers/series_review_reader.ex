defmodule Bolognesa.Series.Application.Ports.Readers.SeriesReviewReader do
  @moduledoc "Reads one review row per series file."
  alias Bolognesa.Series.Domain.ReadModels.ReviewEpisode
  alias Bolognesa.Series.Domain.ReadModels.ReviewSeriesFile
  @type adapter :: module()
  @typedoc "`:review` holds the files that can be resolved now; `:other`, the rest of the queue."
  @type queue :: :review | :other
  @callback fetch_series_review_item(pos_integer()) ::
              {:ok, {ReviewSeriesFile.t(), [ReviewEpisode.t()]}}
              | :not_found
              | {:error, :unavailable}
  @callback list_series_review_items(queue(), page :: pos_integer()) ::
              {:ok,
               {[{ReviewSeriesFile.t(), [ReviewEpisode.t()]}], non_neg_integer(),
                page_size :: pos_integer()}}
              | {:error, :unavailable}
end
