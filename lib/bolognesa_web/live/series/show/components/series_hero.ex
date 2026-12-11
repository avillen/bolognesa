defmodule BolognesaWeb.Series.Show.Components.SeriesHero do
  @moduledoc false
  use BolognesaWeb, :html
  alias BolognesaWeb.MediaComponents
  alias BolognesaWeb.Series.Components.ContinueLink

  attr :series, :any, required: true
  attr :total, :integer, required: true
  attr :continue_target, :any, default: nil
  attr :series_params, :map, required: true

  @spec series_hero(map()) :: Phoenix.LiveView.Rendered.t()
  def series_hero(assigns) do
    ~H"""
    <div class="media-hero">
      <div :if={@series.backdrop_path} class="media-backdrop">
        <img
          id={"series-backdrop-#{@series.id}"}
          phx-hook="ImageFallback"
          phx-update="ignore"
          src={MediaComponents.tmdb_image_url(@series.backdrop_path, "w780")}
          alt={gettext("Imagen de %{value0}", value0: @series.title)}
          class="size-full object-cover"
        />
      </div>
      <div class="media-hero-content">
        <div class="media-hero-poster">
          <div class="media-art-fallback" aria-hidden="true">
            <.icon name="hero-tv" class="size-10" />
          </div>
          <img
            :if={@series.poster_path}
            id={"series-detail-poster-#{@series.id}"}
            phx-hook="ImageFallback"
            phx-update="ignore"
            src={MediaComponents.tmdb_image_url(@series.poster_path, "w342")}
            alt={gettext("Cartel de %{value0}", value0: @series.title)}
            class="absolute inset-0 size-full object-cover"
          />
        </div>
        <div class="media-hero-copy">
          <p class="media-eyebrow">{gettext("Series")}</p>
          <h1 id="series-title" class="text-2xl font-bold text-ink tracking-title">
            {@series.title}
          </h1>
          <p class="mt-4 flex flex-wrap items-center gap-3 text-sm text-muted">
            <span>{@series.year || gettext("Año desconocido")}</span>
            <span aria-hidden="true" class="text-accent">/</span>
            <span>{ngettext(
              "%{count} temporada en tu biblioteca",
              "%{count} temporadas en tu biblioteca",
              @total
            )}</span>
          </p>
          <ContinueLink.continue_link
            :if={@continue_target}
            id="series-continue"
            target={@continue_target}
            series_params={@series_params}
            class={button_variant(%{}, "mt-5")}
          />
        </div>
      </div>
    </div>
    """
  end
end
