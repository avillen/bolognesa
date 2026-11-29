defmodule Bolognesa.Accounts.Application.UseCases.ChangePassword do
  @moduledoc """
  Replace the actor's own password and revoke every other session of the account.

  The session identified by the given token is kept.
  """
  alias Bolognesa.Accounts.Application.Credentials
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Application.Ports.Services.PasswordHasher
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Accounts.Domain.Entities.Session
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.Policies.Authorization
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
  def call(actor, token, current, new, repository, hasher) do
    with :ok <- Authorization.authorize(actor, :browse),
         {:ok, token_hash} <- SessionToken.decode(token),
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
      # Anonymous callers, and tokens that cannot identify the session to keep.
      {:error, reason} when reason in [:forbidden, :unauthenticated] ->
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

  defp verify_current(actor, password, repository, hasher) do
    case Credentials.verify(actor.email, password, repository, hasher) do
      {:ok, {%User{id: id}, hash}} when id == actor.id -> {:ok, hash}
      # The email now belongs to another account.
      {:ok, _} -> {:error, :invalid_credentials}
      error -> error
    end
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
