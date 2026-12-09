defmodule BolognesaWeb.Setup.Forms.Admin do
  alias BolognesaWeb.AccountFields
  alias Ecto.Changeset

  @moduledoc "Validation for the first administrator form."
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :name, :string
    field :email, :string
    field :password, :string, virtual: true, redact: true
    field :password_confirmation, :string, virtual: true, redact: true
  end

  @spec changeset(map()) :: Changeset.t()
  def changeset(params \\ %{}) do
    %__MODULE__{}
    |> cast(params, [:name, :email, :password, :password_confirmation])
    |> validate_required([:name, :email, :password, :password_confirmation])
    |> validate_length(:name, max: 120)
    |> AccountFields.validate_email()
    |> AccountFields.validate_password()
    |> validate_confirmation(:password, required: true)
  end
end
