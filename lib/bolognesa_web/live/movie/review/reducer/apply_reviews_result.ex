defmodule BolognesaWeb.Movie.Review.Reducer.ApplyReviewsResult do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [stream: 4]
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t(), reference(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, ref, result) do
    case AsyncRequest.complete(socket, :reviews, ref) do
      {:ok, socket} -> socket |> assign(:loading?, false) |> apply_result(result)
      :stale -> socket
    end
  end

  defp apply_result(socket, {:ok, {:ok, %{items: items, total: total, page_size: page_size}}}) do
    socket
    |> assign(:total, total)
    |> assign(:page_size, page_size)
    |> stream(:reviews, items, reset: true)
  end

  defp apply_result(socket, _),
    do: assign(socket, :error, gettext("No se pudo cargar la revisión."))
end
