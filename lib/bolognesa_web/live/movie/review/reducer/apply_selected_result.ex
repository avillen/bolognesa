defmodule BolognesaWeb.Movie.Review.Reducer.ApplySelectedResult do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3]
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t(), reference(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, ref, result) do
    case AsyncRequest.complete(socket, :selected, ref) do
      {:ok, socket} -> apply_result(socket, result)
      :stale -> socket
    end
  end

  defp apply_result(socket, {:ok, {:ok, item}}), do: assign(socket, :selected_item, item)

  # An absent (`:not_found`), forbidden or unreadable file is not offered for correction.
  defp apply_result(socket, _result) do
    socket
    |> assign(:selected_file_id, nil)
    |> assign(:selected_item, nil)
    |> assign(:feedback, gettext("Archivo inválido."))
  end
end
