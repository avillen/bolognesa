defmodule BolognesaWeb.Movie.Review.Reducer.Load do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3]
  alias Bolognesa.Movies
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    actor = socket.assigns.current_scope.actor
    page = socket.assigns.page
    queue = socket.assigns.queue

    socket
    |> assign(:loading?, true)
    |> assign(:error, nil)
    |> AsyncRequest.start(:reviews, fn -> Movies.list_review_items(actor, page, queue) end)
  end
end
