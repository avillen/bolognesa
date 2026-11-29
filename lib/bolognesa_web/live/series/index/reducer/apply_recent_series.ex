defmodule BolognesaWeb.Series.Index.Reducer.ApplyRecentSeries do
  @moduledoc "Shows the recently watched series."
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, result), do: Catalog.apply_recent(socket, :recent_series, result)
end
