defmodule BolognesaWeb.Movie.Index.Reducer.LoadRecentMovies do
  @moduledoc "Loads the account's recently watched movies independently of the catalog."
  alias Bolognesa.Movies
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    actor = socket.assigns.current_scope.actor
    library_id = socket.assigns.navigation.active_library_id

    Catalog.load_recent(socket, :recent_movies, fn ->
      Movies.list_recent_movies(actor, library_id)
    end)
  end
end
