defmodule BolognesaWeb.Home.Reducer.LoadRecent do
  @moduledoc "Reads one library's recent plays, independently of the other libraries."
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [cancel_async: 2, start_async: 3]
  alias Bolognesa.Movies
  alias Bolognesa.Music
  alias Bolognesa.Series

  @spec call(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def call(socket, %{id: id, content_type: type}) do
    actor = socket.assigns.current_scope.actor
    key = {:recent, id}

    socket
    |> assign(:shelves, Map.put(socket.assigns.shelves, id, %{status: :loading, items: []}))
    |> cancel_async(key)
    |> start_async(key, fn -> read(type, actor, id) end)
  end

  defp read(:movie, actor, id), do: Movies.list_recent_movies(actor, id)
  defp read(:series, actor, id), do: Series.list_recent_series(actor, id)
  defp read(:music, actor, id), do: Music.list_recent_albums(actor, id)
end
