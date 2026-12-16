defmodule BolognesaWeb.Series.Episode.Components.VersionCard do
  @moduledoc false
  use BolognesaWeb, :html

  alias BolognesaWeb.MediaComponents

  attr :version, :any, required: true
  attr :episode_id, :integer, required: true
  attr :parts, :list, required: true
  attr :selected_file_id, :any, required: true
  attr :admin?, :boolean, required: true

  @spec version_card(map()) :: Phoenix.LiveView.Rendered.t()
  def version_card(assigns) do
    ~H"""
    <Card.card tag="article" id={"episode-version-#{@version.id}"} class="episode-version">
      <div class="flex flex-wrap items-center gap-2">
        <h3 class="text-sm font-semibold text-ink">
          <span :if={is_nil(@version.part_number) && @parts != []}>{gettext("Episodio completo")} · </span>{@version.format ||
            gettext("Archivo de vídeo")} · {Float.round(
            @version.size_bytes / 1_048_576,
            1
          )} MB
        </h3>
        <Badge.badge
          :if={@version.id == @selected_file_id}
          id={"episode-selected-#{@version.id}"}
        >
          {gettext("Seleccionada")}
        </Badge.badge>
        <span :if={@version.availability != :available} class="text-xs text-muted">{gettext(
          "No disponible"
        )}</span>
      </div>
      <details
        id={"episode-technical-#{@version.id}"}
        class="episode-technical"
        phx-mounted={JS.ignore_attributes("open")}
      >
        <summary>{gettext("Detalles del archivo")}</summary>
        <p :if={@version.codecs != []}>{Enum.join(@version.codecs, " / ")}</p>
        <p :if={@version.duration_ms}>
          {gettext("Duración:")} {div(@version.duration_ms, 60_000)} min
        </p>
        <p :if={length(@version.episode_numbers) > 1}>
          {gettext("Contiene episodios")} {Enum.join(@version.episode_numbers, ", ")}
        </p>
        <p>
          {if @version.origin == :manual,
            do: gettext("Identificación manual"),
            else: gettext("Identificación automática")}{if @admin? && @version.needs_review?,
            do: gettext(" · Revisar"),
            else: ""}
        </p>
        <.link
          :if={@admin?}
          navigate={~p"/series/review?#{%{file_id: @version.id}}"}
          id={"episode-correct-#{@version.id}"}
          class={button_variant(%{variant: "outline"})}
        >
          {gettext("Corregir identificación")}
        </.link>
      </details>
      <Button.button
        :if={@version.availability == :available && @version.id != @selected_file_id}
        id={"episode-play-#{@version.id}"}
        type="button"
        phx-click="play"
        phx-value-file_id={@version.id}
        variant="outline"
        class="series-episode-play"
      >
        {gettext("Elegir esta versión")}
      </Button.button>
      <MediaComponents.download_link
        :if={@version.availability == :available}
        id={"episode-download-#{@version.id}"}
        href={~p"/episodes/#{@episode_id}/media/#{@version.id}?download=1"}
      >{gettext("Descargar")}</MediaComponents.download_link>
    </Card.card>
    """
  end
end
