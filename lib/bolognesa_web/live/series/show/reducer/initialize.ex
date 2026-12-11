defmodule BolognesaWeb.Series.Show.Reducer.Initialize do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [stream: 3]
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
        total: 0,
        continue_target: nil,
        request_id: nil
      )
      |> stream(:seasons, [])
end
