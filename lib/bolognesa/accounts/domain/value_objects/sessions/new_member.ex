defmodule Bolognesa.Accounts.Domain.ValueObjects.Sessions.NewMember do
  @moduledoc "Validated details for a member account created by the administrator."
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.AccountFields

  @type attrs :: %{optional(:name | :email) => String.t()}
  @type validation_errors :: %{optional(:name | :email) => String.t()}
  @type t :: %__MODULE__{
          name: User.name(),
          email: User.email()
        }

  defstruct [:name, :email]

  @spec new(attrs()) :: {:ok, t()} | {:error, {:invalid, validation_errors()}}
  def new(attrs) when is_map(attrs) do
    name = AccountFields.normalize_name(Map.get(attrs, :name))
    email = AccountFields.normalize_email(Map.get(attrs, :email))

    errors =
      %{}
      |> AccountFields.validate_name(name)
      |> AccountFields.validate_email(email)

    if map_size(errors) == 0,
      do: {:ok, %__MODULE__{name: name, email: email}},
      else: {:error, {:invalid, errors}}
  end

  def new(_), do: {:error, {:invalid, %{name: "invalid", email: "invalid"}}}
end
