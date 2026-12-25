defmodule Bolognesa.Movies.Application.Ports.Readers.MovieReviewReader do
  @moduledoc "Read domain records needed to assemble an identification review page."

  alias Bolognesa.Movies.Domain.Entities.Identification
  alias Bolognesa.Movies.Domain.ReadModels.ReviewMovie
  alias Bolognesa.Movies.Domain.ReadModels.ReviewMovieFile

  @type adapter :: atom()
  @typedoc "`:review` holds the files that can be resolved now; `:other`, the rest of the queue."
  @type queue :: :review | :other
  @type entry :: {Identification.t(), ReviewMovieFile.t(), ReviewMovie.t() | nil}
  @type result :: {[entry()], non_neg_integer(), page_size :: pos_integer()}

  @callback list_review_items(queue(), pos_integer()) :: {:ok, result()} | {:error, :unavailable}

  @doc "Reads one movie file for correction, whether or not it is in the review queue."
  @callback fetch_review_item(file_id :: pos_integer()) ::
              {:ok, entry()} | :not_found | {:error, :unavailable}
end
