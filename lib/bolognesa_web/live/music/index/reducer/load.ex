defmodule BolognesaWeb.Music.Index.Reducer.Load do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3, to_form: 2]
  import Phoenix.LiveView, only: [cancel_async: 2, start_async: 3]
  alias BolognesaWeb.Music.Index.Reads
  alias BolognesaWeb.Music.Index.State.Browse

  @spec call(Phoenix.LiveView.Socket.t(), String.t(), pos_integer()) ::
          Phoenix.LiveView.Socket.t()
  def call(socket, query, page), do: socket |> cancel_superseded() |> load(query, page)

  # A new request discards the previous results, so stop their reads instead of letting them run.
  defp cancel_superseded(socket) do
    request_id = socket.assigns.request_id

    Enum.reduce(
      socket.assigns.visible_track_ids,
      cancel_async(socket, {:music_tracks, request_id}),
      &cancel_async(&2, {:listening_activity, request_id, &1})
    )
  end

  defp load(%{assigns: %{browse_kind: :home}} = socket, _query, _page),
    do: Browse.reset(socket, false)

  defp load(socket, query, page) do
    request_id = make_ref()

    socket =
      socket
      |> assign(:query, query)
      |> assign(:page, page)
      |> assign(:loading?, true)
      |> assign(:error, nil)
      |> assign(:request_id, request_id)
      |> assign(:form, to_form(%{"query" => query}, as: :search))

    start_async(socket, {:music_tracks, request_id}, Reads.page(socket))
  end
end
