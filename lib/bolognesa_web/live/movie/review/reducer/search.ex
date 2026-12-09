defmodule BolognesaWeb.Movie.Review.Reducer.Search do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3, to_form: 2]
  alias Bolognesa.Movies
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t(), String.t()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{saving?: true}} = socket, _query), do: socket

  def call(socket, query) do
    actor = socket.assigns.current_scope.actor

    socket
    |> assign(:searching?, true)
    |> assign(:candidates, [])
    |> assign(:form, to_form(%{"query" => query, "tmdb_id" => ""}, as: :correction))
    |> AsyncRequest.start(:candidates, fn -> Movies.search_candidates(actor, query) end)
  end
end
