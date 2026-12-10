defmodule Bolognesa.Movies.Infrastructure.Readers.EctoWatchedMoviesReader do
  @moduledoc false
  @behaviour Bolognesa.Movies.Application.Ports.Readers.WatchedMoviesReader
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.MoviePlaySchema
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Infrastructure.Persistence.MovieWatchedSchema
  alias Bolognesa.Movies.Infrastructure.Readers.ConfirmedFiles
  alias Bolognesa.Movies.Infrastructure.Readers.EctoMoviesReader.MovieMapper
  alias Bolognesa.Repo

  @impl true
  def fetch_watched(user_id, movie_id) do
    Availability.run(fn ->
      # An aggregate without GROUP BY yields one row even with no plays or watched row.
      plays =
        from play in MoviePlaySchema,
          where: play.user_id == ^user_id and play.movie_id == ^movie_id,
          select: %{count: count()}

      {:ok,
       Repo.one(
         from(plays in subquery(plays),
           left_join: watched in MovieWatchedSchema,
           on: watched.user_id == ^user_id and watched.movie_id == ^movie_id,
           select: {watched.last_watched_at, plays.count}
         ),
         log: false
       )}
    end)
  end

  @impl true
  def fetch_movie(movie_id) do
    Availability.run(fn ->
      if Repo.exists?(from(movie in MovieSchema, where: movie.id == ^movie_id), log: false),
        do: :ok,
        else: :not_found
    end)
  end

  @impl true
  def list_recent_movies(user_id, library_id) do
    Availability.run(fn ->
      movies =
        from(watched in MovieWatchedSchema,
          join: movie in MovieSchema,
          on: movie.id == watched.movie_id,
          where: watched.user_id == ^user_id,
          order_by: [desc: watched.last_watched_at, asc: movie.id],
          limit: 3,
          select: movie
        )
        |> in_library(library_id)
        |> Repo.all(log: false)

      {:ok, Enum.map(movies, &MovieMapper.to_movie/1)}
    end)
  end

  defp in_library(query, nil), do: query

  defp in_library(query, library_id) do
    ids = ConfirmedFiles.movie_ids(library_id)
    where(query, [_watched, movie], movie.id in subquery(ids))
  end

  @impl true
  def fetch_played_movie(movie_id, file_id) do
    Availability.run(fn ->
      played? =
        Repo.exists?(
          from([identification, file] in ConfirmedFiles.query(),
            where:
              file.id == ^file_id and file.availability == :available and
                identification.movie_id == ^movie_id
          ),
          log: false
        )

      if played?, do: :ok, else: :not_found
    end)
  end
end
