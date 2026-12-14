defmodule BolognesaWeb.Library.Index.Reducer.RenameCoordinator do
  @moduledoc "Renames the prepared library and, once renamed, reloads the rows and navigation."
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3, to_form: 2]

  alias Bolognesa.Libraries
  alias BolognesaWeb.Library.Index.Forms.Library
  alias BolognesaWeb.Library.Index.Reducer.FetchScanStatuses
  alias BolognesaWeb.Library.Index.SaveErrors
  alias BolognesaWeb.Library.Index.ScanStatuses
  alias BolognesaWeb.LibraryNavigation
  alias Ecto.Changeset

  @spec call(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{rename_target: %{id: id}}} = socket, params) do
    changeset = Library.rename_changeset(params)

    if changeset.valid?, do: rename(socket, id, changeset), else: show(socket, changeset, nil)
  end

  def call(socket, _params), do: socket

  defp rename(socket, id, changeset) do
    name = Changeset.get_field(changeset, :name)

    case Libraries.rename_library(socket.assigns.current_scope.actor, id, name) do
      {:ok, library} ->
        socket
        |> assign(:rename_target, nil)
        |> assign(:success, gettext("Biblioteca renombrada a «%{name}».", name: library.name))
        |> LibraryNavigation.refresh()
        # A status reload started before the rename would bring the old name back.
        |> ScanStatuses.cancel()
        |> FetchScanStatuses.call()

      {:error, reason} ->
        show(socket, changeset, SaveErrors.message(reason))
    end
  end

  defp show(socket, changeset, error) do
    socket
    |> assign(:rename_form, to_form(%{changeset | action: :insert}, as: :rename))
    |> assign(:rename_error, error)
    |> assign(:success, nil)
  end
end
