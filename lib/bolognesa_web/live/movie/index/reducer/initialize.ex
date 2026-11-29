defmodule BolognesaWeb.Movie.Index.Reducer.Initialize do
  @moduledoc false
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket), do: Catalog.initialize(socket, :movies, :recent_movies)
end
