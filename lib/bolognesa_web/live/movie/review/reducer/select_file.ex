defmodule BolognesaWeb.Movie.Review.Reducer.SelectFile do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3, to_form: 2]
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t(), pos_integer() | nil) :: Phoenix.LiveView.Socket.t()
  def call(socket, file_id) do
    socket
    |> AsyncRequest.cancel(:candidates)
    |> AsyncRequest.cancel(:correction)
    |> AsyncRequest.cancel(:selected)
    |> assign(:selected_file_id, file_id)
    |> assign(:selected_item, nil)
    |> assign(:candidates, [])
    |> assign(:choice, nil)
    |> assign(:searching?, false)
    |> assign(:saving?, false)
    |> assign(:form, to_form(%{"query" => "", "tmdb_id" => ""}, as: :correction))
    |> assign(:feedback, nil)
  end
end
