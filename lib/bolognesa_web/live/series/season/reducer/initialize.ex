defmodule BolognesaWeb.Series.Season.Reducer.Initialize do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [stream: 3, stream_configure: 3]
  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket),
    do:
      socket
      |> assign(
        page_title: gettext("Series"),
        detail: nil,
        loading?: true,
        error: nil,
        content_id: 0,
        page: 1,
        page_size: 0,
        total: 0,
        request_id: nil
      )
      |> stream_configure(:episodes, dom_id: &"episodes-#{&1.key}")
      |> stream(:episodes, [])
end
