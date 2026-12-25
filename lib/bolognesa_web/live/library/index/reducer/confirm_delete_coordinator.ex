defmodule BolognesaWeb.Library.Index.Reducer.ConfirmDeleteCoordinator do
  @moduledoc "Deletes the prepared library only when the confirmed one matches it, then reloads the statuses."
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3]

  alias Bolognesa.Libraries
  alias BolognesaWeb.Library.Index.LibraryRows
  alias BolognesaWeb.Library.Index.Reducer.FetchScanStatuses
  alias BolognesaWeb.Library.Index.ScanStatuses
  alias BolognesaWeb.LibraryNavigation

  @spec call(Phoenix.LiveView.Socket.t(), String.t()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{delete_target: %{id: id} = target}} = socket, web_id)
      when is_integer(id) do
    socket = assign(socket, :delete_target, nil)
    if Integer.to_string(id) == web_id, do: delete(socket, target), else: socket
  end

  def call(socket, _web_id), do: assign(socket, :delete_target, nil)

  defp delete(socket, target) do
    case Libraries.delete_library(socket.assigns.current_scope.actor, target.id) do
      :ok ->
        socket
        # A status reload started before the deletion would list the library again.
        |> ScanStatuses.cancel()
        |> LibraryRows.delete(target.id)
        |> LibraryNavigation.refresh()
        |> assign(:scan_feedback, nil)
        |> assign(:success, gettext("Biblioteca «%{name}» borrada.", name: target.name))
        |> FetchScanStatuses.call()

      {:error, reason} ->
        socket
        |> assign(:success, nil)
        |> assign(:scan_feedback, message(reason))
    end
  end

  defp message(:not_found), do: gettext("No se encontró la biblioteca.")
  defp message(:forbidden), do: gettext("No tienes permiso para borrar esta biblioteca.")

  defp message(:scan_in_progress),
    do: gettext("No se puede borrar mientras hay un escaneo en curso. Espera a que termine.")

  defp message(:inspection_in_progress),
    do:
      gettext(
        "No se puede borrar mientras se analizan archivos de esta biblioteca. Espera a que termine."
      )

  defp message(:identification_in_progress),
    do:
      gettext(
        "No se puede borrar mientras se identifican archivos de esta biblioteca. Espera a que termine."
      )

  defp message(:music_refresh_in_progress),
    do:
      gettext(
        "No se puede borrar mientras se actualiza la música de esta biblioteca. Espera a que termine."
      )

  defp message(:playback_in_progress),
    do:
      gettext(
        "No se puede borrar mientras se reproduce un archivo de esta biblioteca. Espera a que termine."
      )

  defp message(_), do: gettext("No se pudo borrar la biblioteca. Vuelve a intentarlo.")
end
