defmodule BolognesaWeb.Series.Review.Reducer.Initialize do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 2, to_form: 2]
  import Phoenix.LiveView, only: [stream: 3, stream_configure: 3]
  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    socket
    |> assign(
      page_title: gettext("Revisión de series"),
      page: 1,
      page_size: 0,
      total: 0,
      loading?: true,
      error: nil,
      feedback: nil,
      selected_file_id: nil,
      selected_item: nil,
      queue: :review,
      advance_from: nil,
      suggestion: nil,
      candidates: [],
      series_id: nil,
      series_title: nil,
      season_number: nil,
      episode_numbers: [],
      missing_episodes: [],
      searching?: false,
      season_loading?: false,
      saving?: false,
      requests: %{},
      search_form: to_form(%{"query" => ""}, as: :search),
      season_form: to_form(%{"number" => "1"}, as: :season),
      selection_form: to_form(%{"episode_numbers" => []}, as: :selection)
    )
    |> stream_configure(:reviews, dom_id: &"series-review-#{&1.file_id}")
    |> stream_configure(:episodes, dom_id: &"select-episode-#{&1.number}")
    |> stream(:reviews, [])
    |> stream(:episodes, [])
  end
end
