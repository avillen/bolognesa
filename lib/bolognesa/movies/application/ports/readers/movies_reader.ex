defmodule Bolognesa.Movies.Application.Ports.Readers.MoviesReader do
  @moduledoc "Read domain records needed for catalog pages and movie details."
  alias Bolognesa.Movies.Domain.ReadModels.Movie
  alias Bolognesa.Movies.Domain.ReadModels.MovieVersion

  @type adapter :: atom()
  @type library_id :: pos_integer() | nil

  @typedoc "One-based page number for a catalog listing."
  @type page_number :: pos_integer()

  @typedoc "Maximum number of items in one catalog page."
  @type page_size :: pos_integer()

  @typedoc "Movie, total and available associated versions, and the account's latest watched date, in that order."
  @type listed_movie ::
          {Movie.t(), MovieVersion.count(), MovieVersion.available_count(), DateTime.t() | nil}

  @callback list_movies(
              user_id :: pos_integer(),
              query :: String.t(),
              page :: page_number(),
              library_id :: library_id()
            ) ::
              {:ok, {[listed_movie()], Movie.count(), page_size()}} | {:error, :unavailable}

  @doc "Returns at most 100 versions ordered by file ID; rejects larger collections without truncation."
  @callback fetch_movie(Movie.id()) ::
              {:ok, {Movie.t(), [MovieVersion.t()]}}
              | :not_found
              | {:error, :unavailable | :too_many_versions}
end
