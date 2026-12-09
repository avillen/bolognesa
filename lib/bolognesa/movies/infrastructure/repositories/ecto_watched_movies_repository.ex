defmodule Bolognesa.Movies.Infrastructure.Repositories.EctoWatchedMoviesRepository do
  @moduledoc false
  @behaviour Bolognesa.Movies.Application.Ports.Repositories.WatchedMoviesRepository
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.MovieWatchedSchema
  alias Bolognesa.Repo

  @impl true
  def mark(user_id, movie_id, watched_at), do: upsert(user_id, movie_id, watched_at, 0)

  @impl true
  def record(user_id, movie_id, watched_at), do: upsert(user_id, movie_id, watched_at, 1)

  # `mark` inserts with 0 and `record` with 1; a conflict adds the inserted count to the stored one.
  defp upsert(user_id, movie_id, watched_at, initial_count) do
    Repo.insert_all(
      MovieWatchedSchema,
      [
        %{
          user_id: user_id,
          movie_id: movie_id,
          last_watched_at: watched_at,
          play_count: initial_count
        }
      ],
      on_conflict: on_conflict(),
      conflict_target: [:user_id, :movie_id],
      log: false
    )

    :ok
  rescue
    DBConnection.ConnectionError -> {:error, :unavailable}
    Postgrex.Error -> {:error, :unavailable}
  end

  defp on_conflict do
    from watched in MovieWatchedSchema,
      update: [
        set: [
          last_watched_at:
            fragment("GREATEST(?, EXCLUDED.last_watched_at)", watched.last_watched_at),
          play_count: fragment("? + EXCLUDED.play_count", watched.play_count)
        ]
      ]
  end

  @impl true
  def delete(user_id, movie_id) do
    from(watched in MovieWatchedSchema,
      where: watched.user_id == ^user_id and watched.movie_id == ^movie_id
    )
    |> Repo.delete_all(log: false)

    :ok
  rescue
    DBConnection.ConnectionError -> {:error, :unavailable}
    Postgrex.Error -> {:error, :unavailable}
  end
end
