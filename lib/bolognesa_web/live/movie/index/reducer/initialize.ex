defmodule BolognesaWeb.Movie.Index.Reducer.Initialize do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3]
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    socket
    |> assign(:page_title, gettext("Películas"))
    |> Catalog.initialize(:movies, :recent_movies)
  end
end
