defmodule Bolognesa.Series.Infrastructure.Repositories.EctoWatchedEntriesRepository do
  @moduledoc false
  @behaviour Bolognesa.Series.Application.Ports.Repositories.WatchedEntriesRepository
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.SeriesWatchedEntrySchema
  alias Bolognesa.Repo

  @impl true
  def mark(user_id, entries, watched_at), do: upsert(user_id, entries, watched_at, :mark)

  @impl true
  def record(user_id, entries, watched_at), do: upsert(user_id, entries, watched_at, :record)

  # A manual mark creates the row uncounted and never touches an existing count.
  defp upsert(user_id, entries, watched_at, kind) do
    rows =
      entries
      |> Enum.uniq()
      |> Enum.map(fn entry ->
        %{
          user_id: user_id,
          episode_id: entry.episode_id,
          part_number: entry.part_number,
          last_watched_at: watched_at,
          play_count: initial_count(kind)
        }
      end)

    Repo.insert_all(SeriesWatchedEntrySchema, rows,
      on_conflict: on_conflict(kind),
      conflict_target: [:user_id, :episode_id, :part_number],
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
    from watched in SeriesWatchedEntrySchema,
      update: [
        set: [
          last_watched_at:
            fragment("GREATEST(?, EXCLUDED.last_watched_at)", watched.last_watched_at)
        ]
      ]
  end

  defp on_conflict(:record) do
    from watched in SeriesWatchedEntrySchema,
      update: [
        set: [
          last_watched_at:
            fragment("GREATEST(?, EXCLUDED.last_watched_at)", watched.last_watched_at),
          play_count: fragment("? + 1", watched.play_count)
        ]
      ]
  end

  @impl true
  def delete(user_id, entry) do
    from(watched in SeriesWatchedEntrySchema,
      where: watched.user_id == ^user_id and watched.episode_id == ^entry.episode_id
    )
    |> with_part(entry.part_number)
    |> Repo.delete_all(log: false)

    :ok
  rescue
    DBConnection.ConnectionError -> {:error, :unavailable}
    Postgrex.Error -> {:error, :unavailable}
  end

  defp with_part(query, nil), do: where(query, [watched], is_nil(watched.part_number))
  defp with_part(query, part), do: where(query, [watched], watched.part_number == ^part)
end
