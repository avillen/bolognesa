defmodule BolognesaWeb.Movie.Review.Reducer.LoadSelected do
  @moduledoc "Reads the selected file and its current movie, even outside the review queue."
  alias Bolognesa.Movies
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{selected_file_id: nil}} = socket), do: socket

  def call(socket) do
    actor = socket.assigns.current_scope.actor
    file_id = socket.assigns.selected_file_id
    AsyncRequest.start(socket, :selected, fn -> Movies.fetch_review_item(actor, file_id) end)
  end
end
