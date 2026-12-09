defmodule Bolognesa.Music.Infrastructure.Repositories.EctoListeningActivityRepository do
  @moduledoc false
  @behaviour Bolognesa.Music.Application.Ports.Repositories.ListeningActivityRepository
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.MusicListeningActivitySchema
  alias Bolognesa.Repo

  @impl true
  def record(user_id, track_id) do
    Availability.run(fn ->
      on_conflict =
        from activity in MusicListeningActivitySchema,
          update: [
            set: [
              last_played_at:
                fragment("GREATEST(?, EXCLUDED.last_played_at)", activity.last_played_at),
              play_count: fragment("? + 1", activity.play_count)
            ]
          ]

      Repo.insert_all(
        MusicListeningActivitySchema,
        [
          %{
            user_id: user_id,
            track_id: track_id,
            last_played_at: DateTime.utc_now(),
            play_count: 1
          }
        ],
        on_conflict: on_conflict,
        conflict_target: [:user_id, :track_id],
        log: false
      )

      :ok
    end)
  end
end
