defmodule Bolognesa.Infrastructure.Persistence.MusicPlaySchema do
  @moduledoc false
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key false
  schema "music_plays" do
    field :user_id, :id
    field :track_id, :id
    field :played_at, :utc_datetime_usec
  end
end
