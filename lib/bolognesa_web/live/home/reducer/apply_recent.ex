defmodule BolognesaWeb.Home.Reducer.ApplyRecent do
  @moduledoc "Stores one library's recent plays; a failure only marks that shelf."
  import Phoenix.Component, only: [assign: 3]

  @spec call(Phoenix.LiveView.Socket.t(), pos_integer(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, library_id, {:ok, {:ok, items}}) do
    status = if items == [], do: :empty, else: :ready
    put(socket, library_id, %{status: status, items: items})
  end

  def call(socket, library_id, _result), do: put(socket, library_id, %{status: :error, items: []})

  defp put(socket, library_id, shelf),
    do: assign(socket, :shelves, Map.put(socket.assigns.shelves, library_id, shelf))
end
