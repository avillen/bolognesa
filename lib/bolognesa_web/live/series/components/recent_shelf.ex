defmodule BolognesaWeb.Series.Components.RecentShelf do
  @moduledoc "Shelf of recently watched series, each with its Continue action."
  use BolognesaWeb, :html
  alias BolognesaWeb.MediaComponents
  alias BolognesaWeb.Series.Components.ContinueLink

  attr :id, :string,
    default: "series-continue-shelf",
    doc: "unique when several shelves share a page"

  attr :heading, :string, default: "h2", values: ~w(h2 h3), doc: "level of the hidden title"
  attr :recent, :list, required: true, doc: "`{series, continue_target}` pairs"
  attr :series_params, :map, required: true

  @spec recent_shelf(map()) :: Phoenix.LiveView.Rendered.t()
  def recent_shelf(assigns) do
    ~H"""
    <section id={@id} aria-labelledby={"#{@id}-title"}>
      <.dynamic_tag tag_name={@heading} id={"#{@id}-title"} class="sr-only">
        {gettext("Seguir viendo")}
      </.dynamic_tag>
      <div class="media-shelf">
        <MediaComponents.shelf_tile
          :for={{{series, target}, index} <- Enum.with_index(@recent)}
          id={"recent-series-#{series.id}"}
          title={series.title}
          navigate={~p"/series/#{series.id}?#{@series_params}"}
          art={series.backdrop_path || series.poster_path}
          icon="hero-tv"
          overview={series.overview}
          lead?={index == 0}
        >
          <:action :let={class}>
            <ContinueLink.continue_link
              id={"recent-series-continue-#{series.id}"}
              target={target}
              series_params={@series_params}
              class={class}
            />
          </:action>
        </MediaComponents.shelf_tile>
      </div>
    </section>
    """
  end
end
