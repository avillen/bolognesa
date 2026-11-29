defmodule Bolognesa.Accounts.Application.UseCases.ChangePassword do
  @moduledoc """
  Replace the actor's own password and revoke every other session of the account.

  The session identified by the given token is kept.
  """
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Application.Ports.Services.PasswordHasher
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Accounts.Domain.Entities.Session
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.AccountFields
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.SessionToken
  alias Bolognesa.Infrastructure.Observability.Events

  @type errors :: %{optional(:current_password | :new_password) => String.t()}
  @type result :: :ok | {:error, :forbidden | {:invalid, errors()} | :unavailable}

  @spec call(
          AuthenticatedUser.t() | nil,
          Session.token() | nil,
          User.password(),
          User.password(),
          UserRepository.adapter(),
          PasswordHasher.adapter()
        ) :: result()
  def call(%AuthenticatedUser{role: role} = actor, token, current, new, repository, hasher)
      when role in [:admin, :member] do
    with {:ok, token_hash} <- SessionToken.decode(token),
         {:ok, current_hash} <- verify_current(actor, current, repository, hasher),
         :ok <- validate_new(new),
         {:ok, _} <-
           repository.replace_own_password(actor.id, current_hash, hasher.hash(new), token_hash) do
      Events.emit(:accounts, :session, :completed, %{
        operation: :change_password,
        user_id: actor.id
      })

      :ok
    else
      {:error, :unauthenticated} ->
        {:error, :forbidden}

      # The verified hash was replaced, or the account deleted, before the write.
      {:error, :not_found} ->
        reject_current(actor)

      {:error, :invalid_credentials} ->
        reject_current(actor)

      {:error, :unavailable} = error ->
        Events.emit(:accounts, :session, :failed, %{
          operation: :change_password,
          reason: :storage_unavailable,
          user_id: actor.id
        })

        error

      {:error, {:invalid, _}} = error ->
        error
    end
  end

  def call(_, _, _, _, _repository, _hasher), do: {:error, :forbidden}

  defp verify_current(actor, password, repository, hasher) do
    case repository.fetch_user_by_email(actor.email) do
      {:error, :unavailable} = error -> error
      found -> match_password(found, actor.id, password, hasher)
    end
  end

  # bcrypt ignores everything after 72 bytes, so longer input must never reach verify.
  defp match_password({:ok, {%User{id: id}, hash}}, id, password, hasher)
       when is_binary(password) and byte_size(password) in 1..72 do
    if :binary.match(password, <<0>>) == :nomatch and hasher.verify(password, hash),
      do: {:ok, hash},
      else: {:error, :invalid_credentials}
  end

  defp match_password(_found, _id, password, hasher) do
    hasher.dummy_verify(password)
    {:error, :invalid_credentials}
  end

  defp validate_new(password) do
    if AccountFields.valid_password?(password),
      do: :ok,
      else: {:error, {:invalid, %{new_password: "invalid"}}}
  end

  defp reject_current(actor) do
    Events.emit(:accounts, :session, :rejected, %{
      operation: :change_password,
      reason: :invalid_credentials,
      user_id: actor.id
    })

    {:error, {:invalid, %{current_password: "invalid"}}}
  end
end
