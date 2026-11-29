defmodule Bolognesa.Movies.Application.UseCases.ListMovies.Response do
  @moduledoc "A page of catalog movie listing results."

  alias Bolognesa.Movies.Application.Ports.Readers.MoviesReader
  alias Bolognesa.Movies.Application.UseCases.ListMovies.Item, as: MovieListItem
  alias Bolognesa.Movies.Domain.ReadModels.Movie

  @type t :: %__MODULE__{
          items: [MovieListItem.t()],
          total: Movie.count(),
          page_size: MoviesReader.page_size()
        }

  defstruct [:items, :total, :page_size]

  @spec from_domain({[MoviesReader.listed_movie()], Movie.count(), MoviesReader.page_size()}) ::
          t()
  def from_domain({rows, total, page_size}) do
    %__MODULE__{
      items: Enum.map(rows, &MovieListItem.from_domain/1),
      total: total,
      page_size: page_size
    }
  end
end
