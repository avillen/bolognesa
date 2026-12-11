defmodule BolognesaWeb.Music.Index.Reducer.Initialize do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3, to_form: 2]
  alias BolognesaWeb.Music.Index.Browse

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    socket
    |> assign(:page_title, gettext("Música"))
    |> assign(:browse_kind, :home)
    |> assign(:artist_id, nil)
    |> assign(:album_id, nil)
    |> assign(:browse_params, %{})
    |> assign(:form, to_form(%{"query" => ""}, as: :search))
    |> Browse.reset(true)
  end
end
