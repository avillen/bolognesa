defmodule Bolognesa.Playback.Infrastructure.Repositories.EctoPositionRepository do
  @moduledoc false
  @behaviour Bolognesa.Playback.Application.Ports.Repositories.PositionRepository

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.PlaybackPositionSchema
  alias Bolognesa.Repo

  @impl true
  def fetch(user_id, file_id) do
    Availability.run(fn ->
      query =
        from position in PlaybackPositionSchema,
          where: position.user_id == ^user_id and position.media_file_id == ^file_id,
          select: position.position_ms

      {:ok, Repo.one(query, log: false)}
    end)
  end

  @impl true
  def save(user_id, file_id, position_ms, now) do
    Availability.run(fn ->
      Repo.insert_all(
        PlaybackPositionSchema,
        [%{user_id: user_id, media_file_id: file_id, position_ms: position_ms, updated_at: now}],
        on_conflict: {:replace, [:position_ms, :updated_at]},
        conflict_target: [:user_id, :media_file_id],
        log: false
      )

      :ok
    end)
  end

  @spec delete_in_transaction!(
          Bolognesa.Playback.transaction_repository(),
          pos_integer(),
          pos_integer()
        ) :: :ok
  def delete_in_transaction!(repo, user_id, file_id) do
    unless repo.in_transaction?(),
      do: raise(ArgumentError, "Playback position clearing requires a transaction")

    from(position in PlaybackPositionSchema,
      where: position.user_id == ^user_id and position.media_file_id == ^file_id
    )
    |> repo.delete_all(log: false)

    :ok
  end
end
