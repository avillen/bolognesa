defmodule BolognesaWeb.Series.Review.Reducer.ResetSelection do
  @moduledoc false
  import Phoenix.Component, only: [assign: 2, to_form: 2]
  import Phoenix.LiveView, only: [stream: 4]
  alias BolognesaWeb.LiveSupport.AsyncRequest
  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    socket
    |> AsyncRequest.cancel(:season)
    |> AsyncRequest.cancel(:candidates)
    |> assign(
      series_id: nil,
      series_title: nil,
      season_number: nil,
      episode_numbers: [],
      missing_episodes: [],
      season_loading?: false,
      searching?: false,
      feedback: nil,
      selection_form: to_form(%{"episode_numbers" => []}, as: :selection)
    )
    |> stream(:episodes, [], reset: true)
  end
end
