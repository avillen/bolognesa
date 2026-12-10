defmodule Bolognesa.Music.Infrastructure.Repositories.EctoListeningActivityRepository do
  @moduledoc false
  @behaviour Bolognesa.Music.Application.Ports.Repositories.ListeningActivityRepository
  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.MusicPlaySchema
  alias Bolognesa.Repo

  @impl true
  def record(user_id, track_id) do
    Availability.run(fn ->
      Repo.insert_all(
        MusicPlaySchema,
        [%{user_id: user_id, track_id: track_id, played_at: DateTime.utc_now()}],
        log: false
      )

      :ok
    end)
  end
end
