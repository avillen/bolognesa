defmodule Bolognesa.Accounts.Application.Credentials do
  @moduledoc """
  Check a password against the account stored for a normalized email.

  An unusable password or an unknown email still costs a dummy verification.
  """
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Application.Ports.Services.PasswordHasher
  alias Bolognesa.Accounts.Domain.Entities.User

  @spec verify(User.email(), User.password(), UserRepository.adapter(), PasswordHasher.adapter()) ::
          {:ok, UserRepository.user_credentials()}
          | {:error, :invalid_credentials | :unavailable}
  def verify(email, password, repository, hasher) do
    if usable?(password),
      do: match_account(repository.fetch_user_by_email(email), password, hasher),
      else: reject(password, hasher)
  end

  # bcrypt ignores everything after 72 bytes, so longer input must never reach verify.
  defp usable?(password) do
    is_binary(password) and byte_size(password) in 1..72 and
      :binary.match(password, <<0>>) == :nomatch
  end

  defp match_account({:ok, {_user, hash} = credentials}, password, hasher) do
    if hasher.verify(password, hash),
      do: {:ok, credentials},
      else: {:error, :invalid_credentials}
  end

  defp match_account(:not_found, password, hasher), do: reject(password, hasher)
  defp match_account({:error, :unavailable} = error, _password, _hasher), do: error

  defp reject(password, hasher) do
    hasher.dummy_verify(password)
    {:error, :invalid_credentials}
  end
end
