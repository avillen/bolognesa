defmodule Bolognesa.Accounts.Application.UseCases.DeleteMember do
  @moduledoc """
  Delete a member together with their sessions and personal state.

  The administrator, or any ID that is not a member, is `:not_found`.
  """
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.Policies.Authorization
  alias Bolognesa.Infrastructure.Observability.Events

  @spec call(AuthenticatedUser.t() | nil, User.id(), UserRepository.adapter()) ::
          :ok | {:error, :forbidden | :not_found | :unavailable}
  def call(actor, user_id, repository) do
    with :ok <- Authorization.authorize(actor, :admin) do
      case repository.delete_member(user_id) do
        {:ok, user} ->
          Events.emit(:accounts, :member, :completed, %{operation: :delete, user_id: user.id})
          :ok

        {:error, :unavailable} = error ->
          Events.emit(:accounts, :member, :failed, %{
            operation: :delete,
            reason: :storage_unavailable
          })

          error

        error ->
          error
      end
    end
  end
end
