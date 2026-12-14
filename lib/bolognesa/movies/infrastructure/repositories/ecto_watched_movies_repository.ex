defmodule Bolognesa.Movies.Infrastructure.Repositories.EctoWatchedMoviesRepository do
  @moduledoc false
  @behaviour Bolognesa.Movies.Application.Ports.Repositories.WatchedMoviesRepository
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.MoviePlaySchema
  alias Bolognesa.Infrastructure.Persistence.MovieWatchedSchema
  alias Bolognesa.Playback
  alias Bolognesa.Repo

  @impl true
  def mark(user_id, movie_id, watched_at) do
    Availability.run(fn ->
      upsert(user_id, movie_id, watched_at)
      :ok
    end)
  end

  @impl true
  def record(user_id, movie_id, file_id, watched_at) do
    Availability.run(fn ->
      {:ok, :ok} =
        Repo.transact(
          fn ->
            upsert(user_id, movie_id, watched_at)

            Repo.insert_all(
              MoviePlaySchema,
              [%{user_id: user_id, movie_id: movie_id, played_at: watched_at}],
              log: false
            )

            Playback.clear_position_in_transaction!(Repo, user_id, file_id)
            {:ok, :ok}
          end,
          log: false
        )

      :ok
    end)
  end

  defp upsert(user_id, movie_id, watched_at) do
    Repo.insert_all(
      MovieWatchedSchema,
      [%{user_id: user_id, movie_id: movie_id, last_watched_at: watched_at}],
      on_conflict:
        from(watched in MovieWatchedSchema,
          update: [
            set: [
              last_watched_at:
                fragment("GREATEST(?, EXCLUDED.last_watched_at)", watched.last_watched_at)
            ]
          ]
        ),
      conflict_target: [:user_id, :movie_id],
      log: false
    )
  end

  @impl true
  def delete(user_id, movie_id) do
    Availability.run(fn ->
      from(watched in MovieWatchedSchema,
        where: watched.user_id == ^user_id and watched.movie_id == ^movie_id
      )
      |> Repo.delete_all(log: false)

      :ok
    end)
  end
end
