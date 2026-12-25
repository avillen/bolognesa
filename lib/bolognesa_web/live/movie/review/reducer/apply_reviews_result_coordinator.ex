defmodule BolognesaWeb.Movie.Review.Reducer.ApplyReviewsResultCoordinator do
  @moduledoc "Applies a fresh queue read: shows it or, after a save, advances."
  alias BolognesaWeb.LiveSupport.AsyncRequest
  alias BolognesaWeb.Movie.Review.Reducer.AdvanceCoordinator
  alias BolognesaWeb.Movie.Review.Reducer.ApplyReviewsResult

  @spec call(Phoenix.LiveView.Socket.t(), reference(), term()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{advance_from: nil}} = socket, ref, result),
    do: ApplyReviewsResult.call(socket, ref, result)

  def call(socket, ref, result) do
    case AsyncRequest.complete(socket, :reviews, ref) do
      {:ok, socket} -> AdvanceCoordinator.call(socket, result)
      :stale -> socket
    end
  end
end
