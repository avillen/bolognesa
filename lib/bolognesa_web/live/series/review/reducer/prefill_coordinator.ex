defmodule BolognesaWeb.Series.Review.Reducer.PrefillCoordinator do
  @moduledoc "Searches the title of a newly opened file."
  alias BolognesaWeb.Series.Review.Reducer.Search
  alias BolognesaWeb.Series.Review.Suggestion

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{selected_item: %{availability: :available} = item}} = socket) do
    case Suggestion.of(item) do
      nil -> socket
      suggestion -> Search.call(socket, suggestion.title)
    end
  end

  def call(socket), do: socket
end
