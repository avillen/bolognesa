defmodule Bolognesa.Accounts.Application.UseCases.CreateMember do
  @moduledoc "Create a member account with a generated initial password, returned only here."
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Application.Ports.Services.PasswordHasher
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.Policies.Authorization
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.GeneratedPassword
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.NewMember
  alias Bolognesa.Infrastructure.Observability.Events

  @type error ::
          :forbidden | {:invalid, NewMember.validation_errors()} | :unavailable

  @spec call(
          AuthenticatedUser.t() | nil,
          NewMember.attrs(),
          UserRepository.adapter(),
          PasswordHasher.adapter()
        ) :: {:ok, {User.t(), User.password()}} | {:error, error()}
  def call(actor, attrs, repository, hasher) do
    with :ok <- Authorization.authorize(actor, :admin),
         {:ok, member} <- NewMember.new(attrs) do
      password = GeneratedPassword.generate()

      case repository.insert_member(member, hasher.hash(password)) do
        {:ok, user} ->
          Events.emit(:accounts, :member, :completed, %{operation: :create, user_id: user.id})
          {:ok, {user, password}}

        {:error, :email_taken} ->
          {:error, {:invalid, %{email: "taken"}}}

        {:error, :unavailable} = error ->
          Events.emit(:accounts, :member, :failed, %{
            operation: :create,
            reason: :storage_unavailable
          })

          error
      end
    end
  end
end
