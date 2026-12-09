defmodule BolognesaWeb.Library.Index.Reducer.FetchScanStatuses do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [start_async: 3, connected?: 1]

  alias Bolognesa.Libraries

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{scan_loading?: true}} = socket),
    do: assign(socket, :scan_refresh_pending?, true)

  def call(socket) do
    if connected?(socket), do: fetch(socket), else: socket
  end

  defp fetch(socket) do
    actor = socket.assigns.current_scope.actor
    request_id = make_ref()

    socket
    |> assign(:scan_refresh_pending?, false)
    |> assign(:scan_request_id, request_id)
    |> assign(:scan_loading?, true)
    |> start_async({:scan_statuses, request_id}, fn -> Libraries.list_library_statuses(actor) end)
  end
end
