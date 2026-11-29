defmodule BolognesaWeb.Users.Forms.Member do
  alias Ecto.Changeset

  @moduledoc "Web input for a new member account."
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :name, :string
    field :email, :string
  end

  @spec changeset(map()) :: Changeset.t()
  def changeset(params \\ %{}) do
    %__MODULE__{}
    |> cast(params, [:name, :email])
    |> validate_required([:name, :email])
    |> validate_length(:name, max: 120)
    |> update_change(:email, &String.trim/1)
    |> validate_format(:email, ~r/\A[^\s@]+@[^\s@]+\.[^\s@]+\z/)
  end
end
