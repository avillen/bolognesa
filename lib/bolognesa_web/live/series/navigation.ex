defmodule BolognesaWeb.Series.Navigation do
  @moduledoc "Validated return context for the series browsing hierarchy."
  import Phoenix.Component, only: [assign: 2]

  alias BolognesaWeb.LiveSupport.CatalogReturn

  @spec assign_context(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def assign_context(socket, params) do
    library_params = socket.assigns.library_params

    series_params =
      CatalogReturn.detail_params(library_params, params["catalog_query"], params["catalog_page"])

    assign(socket,
      series_params: series_params,
      catalog_params: CatalogReturn.catalog_params(library_params, params),
      season_params: CatalogReturn.put_page(series_params, :page, params["season_page"])
    )
  end

  @spec episode_params(map(), pos_integer()) :: map()
  def episode_params(series_params, page),
    do: CatalogReturn.put_page(series_params, :season_page, page)

  @spec episode_play_params(map(), pos_integer(), map()) :: map()
  def episode_play_params(series_params, page, target),
    do: Map.put(episode_target_params(series_params, page, target), :play, 1)

  @spec episode_target_params(map(), pos_integer(), map()) :: map()
  def episode_target_params(series_params, page, target) do
    params = episode_params(series_params, page)

    case Map.get(target, :part_number) do
      nil -> params
      part -> Map.put(params, :part, part)
    end
  end
end
