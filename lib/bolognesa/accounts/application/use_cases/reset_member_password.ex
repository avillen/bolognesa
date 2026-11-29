defmodule Bolognesa.Accounts.Application.UseCases.ResetMemberPassword do
  @moduledoc """
  Replace a member's password with a generated one and revoke the member's sessions.

  The administrator, or any ID that is not a member, is `:not_found`.
  """
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Application.Ports.Services.PasswordHasher
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.Policies.Authorization
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.GeneratedPassword
  alias Bolognesa.Infrastructure.Observability.Events

  @spec call(
          AuthenticatedUser.t() | nil,
          User.id(),
          UserRepository.adapter(),
          PasswordHasher.adapter()
        ) ::
          {:ok, {User.t(), User.password()}} | {:error, :forbidden | :not_found | :unavailable}
  def call(actor, user_id, repository, hasher) do
    with :ok <- Authorization.authorize(actor, :admin) do
      password = GeneratedPassword.generate()

      case repository.replace_member_password(user_id, hasher.hash(password)) do
        {:ok, user} ->
          Events.emit(:accounts, :member, :completed, %{operation: :reset, user_id: user.id})
          {:ok, {user, password}}

        {:error, :unavailable} = error ->
          Events.emit(:accounts, :member, :failed, %{
            operation: :reset,
            reason: :storage_unavailable
          })

          error

        error ->
          error
      end
    end
  end
end
