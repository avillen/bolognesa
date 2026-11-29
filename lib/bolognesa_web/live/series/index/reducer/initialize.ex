defmodule BolognesaWeb.Series.Index.Reducer.Initialize do
  @moduledoc false
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket), do: Catalog.initialize(socket, :series, :recent_series)
end
