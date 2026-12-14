defmodule Bolognesa.Libraries.Application.Ports.Repositories.LibraryRepository do
  @moduledoc "Persistence needed to configure libraries."
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.LibraryName
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewLibrary
  @type adapter :: module()
  @typedoc "Work that keeps a library from being deleted."
  @type active_work ::
          :scan_in_progress
          | :inspection_in_progress
          | :identification_in_progress
          | :music_refresh_in_progress
          | :playback_in_progress
  @callback insert(NewLibrary.t()) ::
              {:ok, Library.t()} | {:error, :duplicate_source | :unavailable}
  @callback list_libraries() :: {:ok, [Library.t()]} | {:error, :unavailable}
  @callback rename(Library.id(), LibraryName.t()) ::
              {:ok, Library.t()} | {:error, :not_found | :unavailable}
  @doc "Deletes the library and everything it owns in one transaction, unless work is active."
  @callback delete(Library.id()) ::
              :ok | {:error, :not_found | active_work() | :unavailable}
end
