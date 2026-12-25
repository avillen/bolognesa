defmodule BolognesaWeb.Movie.Review.Reducer.Search do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3, to_form: 2]
  alias Bolognesa.Movies
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t(), String.t()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{saving?: true}} = socket, _query), do: socket

  def call(socket, query) do
    actor = socket.assigns.current_scope.actor

    socket =
      socket
      |> assign(:candidates, [])
      |> assign(:choice, nil)
      |> assign(:feedback, nil)
      |> assign(:form, to_form(%{"query" => query, "tmdb_id" => ""}, as: :correction))

    if String.trim(query) == "" do
      socket |> AsyncRequest.cancel(:candidates) |> assign(:searching?, false)
    else
      socket
      |> assign(:searching?, true)
      |> AsyncRequest.start(:candidates, fn -> Movies.search_candidates(actor, query) end)
    end
  end
end
