defmodule BolognesaWeb.Series.Review.Reducer.CloseFileCoordinator do
  @moduledoc "Clears everything that belongs to the open file before another one is shown."
  import Phoenix.Component, only: [assign: 2, to_form: 2]
  alias BolognesaWeb.Series.Review.Reducer.ResetSelection

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    socket
    |> ResetSelection.call()
    |> assign(
      selected_item: nil,
      suggestion: nil,
      candidates: [],
      search_form: to_form(%{"query" => ""}, as: :search),
      season_form: to_form(%{"number" => "1"}, as: :season)
    )
  end
end
