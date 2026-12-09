defmodule Bolognesa.Movies.Application.UseCases.FetchMovie do
  @moduledoc "Authorize a movie detail read with the account's watched date and play count."
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Movies.Application.Ports.Readers.MoviesReader
  alias Bolognesa.Movies.Application.Ports.Readers.WatchedMoviesReader
  alias Bolognesa.Movies.Application.UseCases.FetchMovie.Response, as: MovieDetail
  alias Bolognesa.Movies.Domain.ReadModels.Movie
  alias Bolognesa.ReadQuery

  @spec call(
          AuthenticatedUser.t(),
          Movie.id(),
          MoviesReader.adapter(),
          WatchedMoviesReader.adapter()
        ) ::
          {:ok, MovieDetail.t()}
          | :not_found
          | {:error, :forbidden | :unavailable | :too_many_versions}
  def call(actor, id, reader, watched_reader) do
    with :ok <- Accounts.authorize(actor, :browse),
         :ok <- ReadQuery.validate_lookup_id(id),
         {:ok, result} <- reader.fetch_movie(id),
         {:ok, watched} <- watched_reader.fetch_watched(actor.id, id) do
      {:ok, MovieDetail.from_domain(result, watched)}
    end
  end
end
