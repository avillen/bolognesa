defmodule BolognesaWeb.Movie.Index.Reducer.ApplyRecentMovies do
  @moduledoc "Shows the recently watched movies."
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, result), do: Catalog.apply_recent(socket, :recent_movies, result)
end
