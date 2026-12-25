defmodule BolognesaWeb.Movie.Review.Reducer.ApplySelectedResultCoordinator do
  @moduledoc "Shows the read file and, when it has just been opened, searches its title."
  alias BolognesaWeb.Movie.Review.Reducer.ApplySelectedResult
  alias BolognesaWeb.Movie.Review.Reducer.Search

  @spec call(Phoenix.LiveView.Socket.t(), reference(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, ref, result) do
    opening? = is_nil(socket.assigns.selected_item)
    socket = ApplySelectedResult.call(socket, ref, result)

    case socket.assigns.selected_item do
      %{availability: :available, suggested_title: title} when opening? and is_binary(title) ->
        Search.call(socket, title)

      _ ->
        socket
    end
  end
end
