defmodule BolognesaWeb.Series.Review.Reducer.ApplyReviewsResultCoordinator do
  @moduledoc "Applies a fresh queue read: shows it, prefills a new file or advances."
  alias BolognesaWeb.LiveSupport.AsyncRequest
  alias BolognesaWeb.Series.Review.Reducer.AdvanceCoordinator
  alias BolognesaWeb.Series.Review.Reducer.ApplyReviewsResult
  alias BolognesaWeb.Series.Review.Reducer.PrefillCoordinator

  @spec call(Phoenix.LiveView.Socket.t(), reference(), {:ok, term()} | {:exit, term()}) ::
          Phoenix.LiveView.Socket.t()
  def call(socket, ref, result) do
    case AsyncRequest.complete(socket, :reviews, ref) do
      {:ok, socket} -> apply_result(socket, result)
      :stale -> socket
    end
  end

  defp apply_result(%{assigns: %{advance_from: nil, selected_item: nil}} = socket, result),
    do: socket |> ApplyReviewsResult.call(result) |> PrefillCoordinator.call()

  defp apply_result(%{assigns: %{advance_from: nil}} = socket, result),
    do: ApplyReviewsResult.call(socket, result)

  defp apply_result(socket, result), do: AdvanceCoordinator.call(socket, result)
end
