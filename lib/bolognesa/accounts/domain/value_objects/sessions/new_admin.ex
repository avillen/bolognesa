defmodule Bolognesa.Accounts.Domain.ValueObjects.Sessions.NewAdmin do
  @moduledoc "Validated details for the administrator before persistence."
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.AccountFields

  @type attrs :: %{optional(:name | :email | :password) => String.t()}
  @type validation_errors :: %{optional(:name | :email | :password) => String.t()}
  @type t :: %__MODULE__{
          name: User.name(),
          email: User.email(),
          password: User.password()
        }

  @derive {Inspect, except: [:password]}
  defstruct [:name, :email, :password]

  @spec new(attrs()) :: {:ok, t()} | {:error, {:invalid, validation_errors()}}
  def new(attrs) when is_map(attrs) do
    name = AccountFields.normalize_name(Map.get(attrs, :name))
    email = AccountFields.normalize_email(Map.get(attrs, :email))
    password = Map.get(attrs, :password)

    errors =
      %{}
      |> AccountFields.validate_name(name)
      |> AccountFields.validate_email(email)
      |> AccountFields.validate_password(password)

    if map_size(errors) == 0 do
      {:ok, %__MODULE__{name: name, email: email, password: password}}
    else
      {:error, {:invalid, errors}}
    end
  end

  def new(_),
    do: {:error, {:invalid, %{name: "invalid", email: "invalid", password: "invalid"}}}
end
