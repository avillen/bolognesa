defmodule Bolognesa.Infrastructure.Persistence.MoviePlaySchema do
  @moduledoc false
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key false
  schema "movie_plays" do
    field :user_id, :id
    field :movie_id, :id
    field :played_at, :utc_datetime_usec
  end
end
