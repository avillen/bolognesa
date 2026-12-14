defmodule Bolognesa.Libraries.Application.UseCases.RenameLibrary do
  @moduledoc "Authorizes and renames one library, then signals it."
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Libraries.Application.Ports.Repositories.LibraryRepository
  alias Bolognesa.Libraries.Application.Ports.Services.LibraryStatusNotifier
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.LibraryName

  @spec call(
          AuthenticatedUser.t() | nil,
          Library.id(),
          LibraryName.t(),
          LibraryRepository.adapter(),
          LibraryStatusNotifier.adapter()
        ) ::
          {:ok, Library.t()}
          | {:error, :forbidden | :invalid_name | :not_found | :unavailable}
  def call(actor, library_id, name, repository, notifications) do
    with :ok <- Accounts.authorize(actor, :admin),
         {:ok, name} <- LibraryName.new(name),
         {:ok, library} <- repository.rename(library_id, name) do
      notifications.notify(library_id)
      {:ok, library}
    end
  end
end
