defmodule Bolognesa.Libraries.Application.UseCases.DeleteLibrary do
  @moduledoc "Authorizes and deletes an idle library with everything it owns, then signals it."
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Libraries.Application.Ports.Repositories.LibraryRepository
  alias Bolognesa.Libraries.Application.Ports.Services.LibraryStatusNotifier
  alias Bolognesa.Libraries.Domain.Entities.Library

  @spec call(
          AuthenticatedUser.t() | nil,
          Library.id(),
          LibraryRepository.adapter(),
          LibraryStatusNotifier.adapter()
        ) ::
          :ok
          | {:error, :forbidden | :not_found | LibraryRepository.active_work() | :unavailable}
  def call(actor, library_id, repository, notifications) do
    with :ok <- Accounts.authorize(actor, :admin),
         :ok <- repository.delete(library_id) do
      notifications.notify(library_id)
      :ok
    end
  end
end
