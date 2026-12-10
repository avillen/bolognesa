defmodule Bolognesa.Music.Infrastructure.Readers.TrackPlays do
  @moduledoc false
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.MusicPlaySchema
  alias Ecto.Query

  @doc """
  The account's latest play and play count per track, to join as a subquery.

  Only that account's plays are aggregated, from the (user_id, track_id, played_at) index.
  """
  @spec query(non_neg_integer()) :: Query.t()
  def query(user_id) do
    from play in MusicPlaySchema,
      where: play.user_id == ^user_id,
      group_by: play.track_id,
      select: %{
        track_id: play.track_id,
        last_played_at: max(play.played_at),
        play_count: count()
      }
  end
end
