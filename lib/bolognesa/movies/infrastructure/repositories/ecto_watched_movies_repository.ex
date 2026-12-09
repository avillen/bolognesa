defmodule Bolognesa.Movies.Infrastructure.Repositories.EctoWatchedMoviesRepository do
  @moduledoc false
  @behaviour Bolognesa.Movies.Application.Ports.Repositories.WatchedMoviesRepository
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.MovieWatchedSchema
  alias Bolognesa.Repo

  @impl true
  def mark(user_id, movie_id, watched_at), do: upsert(user_id, movie_id, watched_at, :mark)

  @impl true
  def record(user_id, movie_id, watched_at), do: upsert(user_id, movie_id, watched_at, :record)

  # A manual mark creates the row uncounted and never touches an existing count.
  defp upsert(user_id, movie_id, watched_at, kind) do
    Repo.insert_all(
      MovieWatchedSchema,
      [
        %{
          user_id: user_id,
          movie_id: movie_id,
          last_watched_at: watched_at,
          play_count: initial_count(kind)
        }
      ],
      on_conflict: on_conflict(kind),
      conflict_target: [:user_id, :movie_id],
      log: false
    )

    :ok
  rescue
    DBConnection.ConnectionError -> {:error, :unavailable}
    Postgrex.Error -> {:error, :unavailable}
  end

  defp initial_count(:mark), do: 0
  defp initial_count(:record), do: 1

  defp on_conflict(:mark) do
    from watched in MovieWatchedSchema,
      update: [
        set: [
          last_watched_at:
            fragment("GREATEST(?, EXCLUDED.last_watched_at)", watched.last_watched_at)
        ]
      ]
  end

  defp on_conflict(:record) do
    from watched in MovieWatchedSchema,
      update: [
        set: [
          last_watched_at:
            fragment("GREATEST(?, EXCLUDED.last_watched_at)", watched.last_watched_at),
          play_count: fragment("? + 1", watched.play_count)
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
