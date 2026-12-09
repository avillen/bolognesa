defmodule BolognesaWeb.Series.Index.Reducer.LoadRecentSeries do
  @moduledoc "Loads the account's recently watched series independently of the catalog."
  alias Bolognesa.Series
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    actor = socket.assigns.current_scope.actor
    library_id = socket.assigns.navigation.active_library_id

    Catalog.load_recent(socket, :recent_series, fn ->
      Series.list_recent_series(actor, library_id)
    end)
  end
end
