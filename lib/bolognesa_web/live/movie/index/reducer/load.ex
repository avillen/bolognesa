defmodule BolognesaWeb.Movie.Index.Reducer.Load do
  @moduledoc false
  alias Bolognesa.Movies
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t(), String.t(), pos_integer()) ::
          Phoenix.LiveView.Socket.t()
  def call(socket, query, page) do
    actor = socket.assigns.current_scope.actor
    library_id = socket.assigns.navigation.active_library_id

    Catalog.load(socket, :movies, query, page, fn ->
      Movies.list_movies(actor, query, page, library_id)
    end)
  end
end
