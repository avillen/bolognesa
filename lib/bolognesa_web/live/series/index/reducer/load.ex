defmodule BolognesaWeb.Series.Index.Reducer.Load do
  @moduledoc false
  alias Bolognesa.Series
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t(), String.t(), pos_integer()) ::
          Phoenix.LiveView.Socket.t()
  def call(socket, query, page) do
    actor = socket.assigns.current_scope.actor
    library_id = socket.assigns.navigation.active_library_id

    Catalog.load(socket, :series, query, page, fn ->
      Series.list_series(actor, query, page, library_id)
    end)
  end
end
