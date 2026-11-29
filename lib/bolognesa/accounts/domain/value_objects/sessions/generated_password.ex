defmodule Bolognesa.Accounts.Domain.ValueObjects.Sessions.GeneratedPassword do
  @moduledoc "Random initial password that the administrator hands over in person."
  alias Bolognesa.Accounts.Domain.Entities.User

  # 12 random bytes encode to 16 Base64url characters, within the 12..72 byte password rule.
  @raw_bytes 12

  @spec generate() :: User.password()
  def generate, do: @raw_bytes |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
end
