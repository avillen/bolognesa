defmodule Bolognesa.Accounts.Application.UseCases.ListUsers do
  @moduledoc "List every account for the administrator."
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.Policies.Authorization

  @spec call(AuthenticatedUser.t() | nil, UserRepository.adapter()) ::
          {:ok, [User.t()]} | {:error, :forbidden | :unavailable}
  def call(actor, repository) do
    with :ok <- Authorization.authorize(actor, :admin), do: repository.list_users()
  end
end
