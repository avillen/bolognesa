defmodule Bolognesa.Movies.Application.UseCases.FetchMovie.Response do
  @moduledoc "Movie detail returned by the catalog read use case, with the account's latest watched date, if any, and play count."

  alias Bolognesa.Movies.Application.UseCases.FetchMovie.Version, as: MovieVersionDto
  alias Bolognesa.Movies.Domain.ReadModels.Movie
  alias Bolognesa.Movies.Domain.ReadModels.MovieVersion

  @type t :: %__MODULE__{
          movie: Movie.t(),
          versions: [MovieVersionDto.t()],
          last_watched_at: DateTime.t() | nil,
          play_count: non_neg_integer()
        }

  defstruct [:movie, :versions, :last_watched_at, play_count: 0]

  @spec from_domain({Movie.t(), [MovieVersion.t()]}, {DateTime.t() | nil, non_neg_integer()}) ::
          t()
  def from_domain({movie, versions}, {last_watched_at, play_count}),
    do: %__MODULE__{
      movie: movie,
      versions: Enum.map(versions, &MovieVersionDto.from_domain/1),
      last_watched_at: last_watched_at,
      play_count: play_count
    }
end
