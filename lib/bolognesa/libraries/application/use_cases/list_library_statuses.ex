defmodule Bolognesa.Libraries.Application.UseCases.ListLibraryStatuses do
  @moduledoc "Authorize and read every library with its scan status and inspection counts."
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Libraries.Application.Ports.Repositories.InspectionRepository
  alias Bolognesa.Libraries.Application.Ports.Repositories.LibraryRepository
  alias Bolognesa.Libraries.Application.Ports.Repositories.ScanRepository
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.ReadModels.Scans.InspectionCounts
  alias Bolognesa.Libraries.Domain.ReadModels.Scans.ScanStatus

  @type entry :: {Library.t(), ScanStatus.t(), InspectionCounts.t()}

  @spec call(
          AuthenticatedUser.t() | nil,
          LibraryRepository.adapter(),
          ScanRepository.adapter(),
          InspectionRepository.adapter()
        ) :: {:ok, [entry()]} | {:error, :forbidden | :unavailable}
  def call(actor, libraries, scans, inspections) do
    with :ok <- Accounts.authorize(actor, :admin),
         {:ok, list} <- libraries.list_libraries(),
         ids = Enum.map(list, & &1.id),
         {:ok, statuses} <- scans.fetch_statuses(ids),
         {:ok, counts} <- inspections.counts_by_library(ids) do
      {:ok, Enum.map(list, &{&1, Map.fetch!(statuses, &1.id), Map.fetch!(counts, &1.id)})}
    end
  end
end
