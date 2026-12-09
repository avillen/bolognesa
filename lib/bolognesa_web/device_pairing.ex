defmodule BolognesaWeb.DevicePairing do
  @moduledoc """
  Sign in a device from the login QR code once a signed-in device approves it.

  The pairing lives only in the waiting LiveView process; see decision 0034.
  """
  use BolognesaWeb, :verified_routes

  alias Bolognesa.Accounts.Domain.Entities.User
  alias BolognesaWeb.Endpoint
  alias Phoenix.PubSub
  alias Phoenix.Token

  @typedoc "Random code that names one waiting login screen."
  @type code :: String.t()

  @code_shape ~r/\A[A-Za-z0-9_-]{22}\z/
  @salt "device pairing"
  @token_max_age_seconds 30

  @spec new_code() :: code()
  def new_code, do: 16 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

  @doc "Whether `value` has the shape of a code from `new_code/0`."
  @spec valid_code?(term()) :: boolean()
  def valid_code?(value), do: is_binary(value) and Regex.match?(@code_shape, value)

  @spec code_url(code()) :: String.t()
  def code_url(code), do: url(~p"/pair/#{code}")

  @spec subscribe(code()) :: :ok | {:error, term()}
  def subscribe(code), do: PubSub.subscribe(Bolognesa.PubSub, topic(code))

  @spec unsubscribe(code()) :: :ok
  def unsubscribe(code), do: PubSub.unsubscribe(Bolognesa.PubSub, topic(code))

  @doc "Notify the login screen waiting on `code`; a rotated or unknown code reaches nobody."
  @spec approve(code(), User.id()) :: :ok | {:error, term()}
  def approve(code, user_id),
    do: PubSub.broadcast(Bolognesa.PubSub, topic(code), {:approved, user_id})

  @spec sign(User.id()) :: String.t()
  def sign(user_id), do: Token.sign(Endpoint, @salt, user_id)

  @doc "A token stays valid until it expires, even after it was used."
  @spec verify(String.t()) :: {:ok, User.id()} | {:error, :invalid | :expired | :missing}
  def verify(token),
    do: Token.verify(Endpoint, @salt, token, max_age: @token_max_age_seconds)

  defp topic(code), do: "pairing:" <> code
end
