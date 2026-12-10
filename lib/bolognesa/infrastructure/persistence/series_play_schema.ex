defmodule Bolognesa.Infrastructure.Persistence.SeriesPlaySchema do
  @moduledoc false
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key false
  schema "series_plays" do
    field :user_id, :id
    field :episode_id, :id
    field :part_number, :integer
    field :played_at, :utc_datetime_usec
  end
end
