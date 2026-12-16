defmodule BolognesaWeb.Music.Index.Browse do
  @moduledoc "Browse state shared by a fresh music screen and the music home, which lists nothing."
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [stream: 4]

  @doc "Empties the page, its feedback and its streams; `loading?` tells whether a read follows."
  @spec reset(Phoenix.LiveView.Socket.t(), boolean()) :: Phoenix.LiveView.Socket.t()
  def reset(socket, loading?) do
    socket
    |> assign(:heading, nil)
    |> assign(:album_artist, nil)
    |> assign(:album_year, nil)
    |> assign(:query, "")
    |> assign(:page, 1)
    |> assign(:total, 0)
    |> assign(:downloadable?, false)
    |> assign(:has_next?, false)
    |> assign(:empty?, false)
    |> assign(:page_size, 0)
    |> assign(:loading?, loading?)
    |> assign(:error, nil)
    |> assign(:request_id, nil)
    |> assign(:visible_track_ids, MapSet.new())
    |> assign(:pending_listening, MapSet.new())
    |> stream(:groups, [], reset: true)
    |> stream(:tracks, [], reset: true)
  end
end
