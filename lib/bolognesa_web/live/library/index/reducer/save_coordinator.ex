defmodule BolognesaWeb.Library.Index.Reducer.SaveCoordinator do
  @moduledoc "Saves a library and, once it exists, reloads the scan statuses."
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3, to_form: 1]

  alias Bolognesa.Libraries

  alias BolognesaWeb.Library.Index.Forms.Library
  alias BolognesaWeb.Library.Index.LibraryRows
  alias BolognesaWeb.Library.Index.Reducer.FetchScanStatuses
  alias BolognesaWeb.Library.Index.SaveErrors
  alias BolognesaWeb.Library.Index.ScanStatuses
  alias BolognesaWeb.Library.Index.State.Library, as: LibraryState
  alias BolognesaWeb.LibraryNavigation
  alias Ecto.Changeset

  @spec call(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def call(socket, params) do
    changeset = Library.changeset(params)
    if changeset.valid?, do: save(socket, changeset), else: invalid(socket, changeset)
  end

  defp save(socket, changeset) do
    attrs = Map.take(Changeset.apply_changes(changeset), [:name, :path, :content_type])

    case Libraries.create_library(socket.assigns.current_scope.actor, attrs) do
      {:ok, library} ->
        socket
        |> LibraryNavigation.refresh()
        |> ScanStatuses.cancel()
        |> assign(:form, to_form(Library.changeset()))
        |> assign(:show_library_form?, false)
        |> assign(:form_error, nil)
        |> assign(
          :success,
          gettext("Biblioteca guardada. La carpeta todavía no se ha escaneado.")
        )
        |> insert_library(library)
        |> FetchScanStatuses.call()

      {:error, reason} ->
        socket
        |> assign(:form_error, SaveErrors.message(reason))
        |> assign(:success, nil)
        |> assign(:form, to_form(%{changeset | action: :insert}))
    end
  end

  defp insert_library(socket, library) do
    index = Enum.find_index(socket.assigns.navigation.libraries, &(&1.id == library.id))
    row = LibraryState.unscanned(library)
    LibraryRows.insert(socket, row, index || -1)
  end

  defp invalid(socket, changeset) do
    socket
    |> assign(:form_error, nil)
    |> assign(:success, nil)
    |> assign(:form, to_form(%{changeset | action: :insert}))
  end
end
