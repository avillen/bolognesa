defmodule Bolognesa.Series.Infrastructure.Repositories.EctoWatchedEntriesRepository do
  @moduledoc false
  @behaviour Bolognesa.Series.Application.Ports.Repositories.WatchedEntriesRepository
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.SeriesPlaySchema
  alias Bolognesa.Infrastructure.Persistence.SeriesWatchedEntrySchema
  alias Bolognesa.Playback
  alias Bolognesa.Repo

  @impl true
  def mark(user_id, entries, watched_at) do
    Availability.run(fn ->
      user_id |> rows(entries) |> upsert(watched_at)
      :ok
    end)
  end

  @impl true
  def record(user_id, entries, file_id, watched_at) do
    Availability.run(fn ->
      rows = rows(user_id, entries)

      {:ok, :ok} =
        Repo.transact(
          fn ->
            upsert(rows, watched_at)
            plays = Enum.map(rows, &Map.put(&1, :played_at, watched_at))
            Repo.insert_all(SeriesPlaySchema, plays, log: false)
            Playback.clear_position_in_transaction!(Repo, user_id, file_id)

            {:ok, :ok}
          end,
          log: false
        )

      :ok
    end)
  end

  defp rows(user_id, entries) do
    entries
    |> Enum.uniq()
    |> Enum.map(&%{user_id: user_id, episode_id: &1.episode_id, part_number: &1.part_number})
  end

  defp upsert(rows, watched_at) do
    watched = Enum.map(rows, &Map.put(&1, :last_watched_at, watched_at))

    Repo.insert_all(SeriesWatchedEntrySchema, watched,
      on_conflict:
        from(watched in SeriesWatchedEntrySchema,
          update: [
            set: [
              last_watched_at:
                fragment("GREATEST(?, EXCLUDED.last_watched_at)", watched.last_watched_at)
            ]
          ]
        ),
      conflict_target: [:user_id, :episode_id, :part_number],
      log: false
    )
  end

  @impl true
  def delete(user_id, entry) do
    Availability.run(fn ->
      from(watched in SeriesWatchedEntrySchema,
        where: watched.user_id == ^user_id and watched.episode_id == ^entry.episode_id
      )
      |> with_part(entry.part_number)
      |> Repo.delete_all(log: false)

      :ok
    end)
  end

  defp with_part(query, nil), do: where(query, [watched], is_nil(watched.part_number))
  defp with_part(query, part), do: where(query, [watched], watched.part_number == ^part)
end
