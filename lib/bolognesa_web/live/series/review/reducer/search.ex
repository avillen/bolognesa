defmodule BolognesaWeb.Series.Review.Reducer.Search do
  @moduledoc false
  import Phoenix.Component, only: [assign: 2, to_form: 2]
  alias Bolognesa.Series
  alias BolognesaWeb.LiveSupport.AsyncRequest
  @spec call(Phoenix.LiveView.Socket.t(), binary()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{saving?: true}} = socket, _), do: socket

  def call(socket, query) do
    actor = socket.assigns.current_scope.actor

    socket =
      assign(socket, candidates: [], search_form: to_form(%{"query" => query}, as: :search))

    if String.trim(query) == "" do
      socket |> AsyncRequest.cancel(:candidates) |> assign(searching?: false)
    else
      socket
      |> assign(searching?: true)
      |> AsyncRequest.start(:candidates, fn -> Series.search_candidates(actor, query) end)
    end
  end
end
