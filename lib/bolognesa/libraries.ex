defmodule Bolognesa.Libraries do
  @moduledoc "Configure and read media libraries."
  alias Bolognesa.Accounts
  alias Bolognesa.Libraries.Application.Ports.Repositories.InspectionRepository
  alias Bolognesa.Libraries.Application.Ports.Repositories.LibraryRepository
  alias Bolognesa.Libraries.Application.UseCases.CreateLibrary
  alias Bolognesa.Libraries.Application.UseCases.DeleteLibrary
  alias Bolognesa.Libraries.Application.UseCases.ListLibraries
  alias Bolognesa.Libraries.Application.UseCases.ListLibraryStatuses
  alias Bolognesa.Libraries.Application.UseCases.RenameLibrary
  alias Bolognesa.Libraries.Application.UseCases.RequestInspectionRefresh
  alias Bolognesa.Libraries.Application.UseCases.StartScan
  alias Bolognesa.Libraries.Application.UseCases.StartScheduledScans

  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Domain.Entities.Scan
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.LibraryName
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewLibrary

  alias Bolognesa.Libraries.Infrastructure.Services.LocalFileSource

  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoInspectionRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoLibraryRepository
  alias Bolognesa.Libraries.Infrastructure.Repositories.EctoScanRepository

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Libraries.Infrastructure.Services.LibraryStatusNotifications

  @spec request_inspection_refresh(AuthenticatedUser.t() | nil, MediaFile.id(), pos_integer()) ::
          InspectionRepository.refresh_result()
          | {:error, :forbidden}
  def request_inspection_refresh(actor, file_id, expected_revision),
    do: RequestInspectionRefresh.call(actor, file_id, expected_revision, EctoInspectionRepository)

  @spec subscribe_status_updates(AuthenticatedUser.t() | nil) ::
          :ok | {:error, :forbidden | :unavailable}
  def subscribe_status_updates(actor) do
    with :ok <- Accounts.authorize(actor, :admin) do
      LibraryStatusNotifications.subscribe()
    end
  end

  @doc "Subscribes the caller to `{:inspection_finished, file_id, outcome}` for one file."
  @spec subscribe_inspection(AuthenticatedUser.t() | nil, MediaFile.id()) ::
          :ok | {:error, :forbidden | :unavailable}
  def subscribe_inspection(actor, file_id) do
    with :ok <- Accounts.authorize(actor, :admin) do
      LibraryStatusNotifications.subscribe_inspection(file_id)
    end
  end

  @spec create_library(AuthenticatedUser.t() | nil, NewLibrary.attrs()) ::
          {:ok, Library.t()}
          | {:error,
             NewLibrary.error()
             | :forbidden
             | :duplicate_source
             | :source_inaccessible
             | :source_outside_roots
             | :unavailable}
  def create_library(actor, attrs),
    do: CreateLibrary.call(actor, attrs, EctoLibraryRepository, LocalFileSource)

  @doc "Changes only the library's name, trimmed, with the same rules as on creation."
  @spec rename_library(AuthenticatedUser.t() | nil, Library.id(), LibraryName.t()) ::
          {:ok, Library.t()}
          | {:error, :forbidden | :invalid_name | :not_found | :unavailable}
  def rename_library(actor, library_id, name),
    do:
      RenameLibrary.call(
        actor,
        library_id,
        name,
        EctoLibraryRepository,
        LibraryStatusNotifications
      )

  @doc """
  Deletes a library, its scans and files, its music, and the movies and series no other
  library's file is linked to. Refuses while work or playback is active. Files on disk stay.
  """
  @spec delete_library(AuthenticatedUser.t() | nil, Library.id()) ::
          :ok
          | {:error, :forbidden | :not_found | LibraryRepository.active_work() | :unavailable}
  def delete_library(actor, library_id),
    do: DeleteLibrary.call(actor, library_id, EctoLibraryRepository, LibraryStatusNotifications)

  @spec list_libraries(AuthenticatedUser.t() | nil) ::
          {:ok, [Library.t()]} | {:error, :forbidden | :unavailable}
  def list_libraries(actor), do: ListLibraries.call(actor, EctoLibraryRepository)

  @spec start_scan(AuthenticatedUser.t() | nil, Library.id(), keyword()) ::
          {:ok, Scan.t()} | {:error, :forbidden | :not_found | :scan_in_progress | :unavailable}
  def start_scan(actor, library_id, opts \\ []),
    do: StartScan.call(actor, library_id, EctoScanRepository, LibraryStatusNotifications, opts)

  @doc "Requests a scan of every library without an actor. For the scheduler only."
  @spec start_scheduled_scans() :: :ok | {:error, :unavailable}
  def start_scheduled_scans,
    do:
      StartScheduledScans.call(
        EctoLibraryRepository,
        EctoScanRepository,
        LibraryStatusNotifications
      )

  @doc "Every library with its scan status and inspection counts, read in a fixed number of queries."
  @spec list_library_statuses(AuthenticatedUser.t() | nil) ::
          {:ok, [ListLibraryStatuses.entry()]} | {:error, :forbidden | :unavailable}
  def list_library_statuses(actor),
    do:
      ListLibraryStatuses.call(
        actor,
        EctoLibraryRepository,
        EctoScanRepository,
        EctoInspectionRepository
      )
end
