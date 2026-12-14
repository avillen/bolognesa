defmodule Bolognesa.Infrastructure.Persistence.PlaybackPositionSchema do
  @moduledoc false
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key false
  schema "playback_positions" do
    field :user_id, :id, primary_key: true
    field :media_file_id, :id, primary_key: true
    field :position_ms, :integer
    field :updated_at, :utc_datetime_usec
  end
end
