defmodule BolognesaWeb.Series.Review.Reducer.PrefillCoordinator do
  @moduledoc "Fills a newly opened file with its current episodes or the filename suggestion."
  import Phoenix.Component, only: [assign: 2]
  alias BolognesaWeb.Series.Review.Reducer.Search

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{selected_item: %{availability: :available} = item}} = socket) do
    case suggestion(item) do
      nil -> socket
      suggestion -> socket |> assign(suggestion: suggestion) |> Search.call(suggestion.title)
    end
  end

  def call(socket), do: socket

  defp suggestion(%{episode_numbers: []} = item), do: item.suggestion

  defp suggestion(item),
    do: %{
      title: item.series_title,
      season_number: item.season_number,
      episode_numbers: item.episode_numbers
    }
end
