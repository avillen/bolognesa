defmodule BolognesaWeb.Movie.Show.Components.VersionCard do
  @moduledoc false
  use BolognesaWeb, :html

  alias BolognesaWeb.MediaComponents

  attr :movie_id, :integer, required: true
  attr :version, :map, required: true
  attr :selected_file_id, :any, required: true
  attr :admin?, :boolean, required: true

  def card(assigns) do
    ~H"""
    <Card.card
      id={"movie-version-#{@version.id}"}
      class="movie-version-card bg-background"
    >
      <div class="movie-version-summary">
        <span class="movie-version-icon" aria-hidden="true"><.icon
          name="hero-film"
          class="size-6"
        /></span>
        <div class="min-w-0">
          <p class="font-semibold text-ink">{gettext("Versión")} {@version.id}</p>
          <Badge.badge
            :if={@version.id == @selected_file_id}
            id={"movie-selected-#{@version.id}"}
            class="mt-1"
          >
            {gettext("Seleccionada")}
          </Badge.badge>
          <p class="mt-1 text-xs text-muted">
            {if @version.origin == :manual,
              do: gettext("Identificación manual"),
              else: gettext("Identificación automática")}{if @admin? && @version.needs_review,
              do: gettext(" · Revisar"),
              else: ""}
          </p>
        </div>
      </div>
      <span class={[
        "movie-version-availability",
        @version.availability == :available && "is-available"
      ]}>{if @version.availability ==
               :available,
             do: gettext("Disponible"),
             else: gettext("No disponible")}</span>
      <div class="movie-version-actions">
        <Button.button
          :if={@version.availability == :available}
          id={"movie-play-#{@version.id}"}
          type="button"
          phx-click="play"
          phx-value-file_id={@version.id}
        >
          {gettext("Reproducir")}
        </Button.button>
        <MediaComponents.download_link
          :if={@version.availability == :available}
          id={"movie-download-#{@version.id}"}
          href={~p"/movies/#{@movie_id}/media/#{@version.id}?download=1"}
        >{gettext("Descargar")}</MediaComponents.download_link>
        <.link
          :if={@admin?}
          navigate={~p"/movies/review?#{%{file_id: @version.id}}"}
          id={"movie-correct-#{@version.id}"}
          class={button_variant(%{variant: "outline"})}
        >{gettext("Corregir")}</.link>
      </div>
    </Card.card>
    """
  end
end
