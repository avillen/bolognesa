defmodule BolognesaWeb.Music.Index.Components.TrackRow do
  @moduledoc "A track and its available playback actions."
  use BolognesaWeb, :html

  alias BolognesaWeb.MediaComponents
  alias BolognesaWeb.Music.Index.Paths

  attr :id, :string, required: true
  attr :track, :any, required: true
  attr :browse_kind, :atom, required: true
  attr :album_id, :integer, default: nil
  attr :active_library_id, :integer, default: nil
  attr :admin?, :boolean, required: true

  @spec track_row(map()) :: Phoenix.LiveView.Rendered.t()
  def track_row(assigns) do
    ~H"""
    <article
      id={@id}
      data-state={@track.state}
      data-track-id={@track.track_id}
      data-file-id={@track.id}
      class="music-track-row"
    >
      <div class="music-track-art" aria-hidden="true">
        <span class="music-track-note">{@track.track_number || ""}</span>
        <span class="music-equalizer" aria-hidden="true"><i></i><i></i><i></i></span>
      </div>
      <div class="music-track-copy">
        <h2 class="font-semibold break-words">{@track.title}</h2><p class="text-sm break-words">
          <.catalog_link path={catalog_path(@track, :artist)}>{@track.artist}</.catalog_link>
          <%= if @browse_kind != :album do %>
            · <.catalog_link path={catalog_path(@track, :album)}>{@track.album}</.catalog_link>
          <% end %>
        </p><p class="music-track-meta">
          <span class="music-track-mobile-duration">{@track.duration}</span>
          <span class="music-track-last-played" title={@track.last_played}>
            <span class="sr-only">{@track.last_played}</span>
            <span :if={@track.last_played_date} class="music-stat" aria-hidden="true">
              <.icon name="hero-clock-micro" class="size-3" />{@track.last_played_date}
            </span>
            <span :if={@track.play_count > 0} class="music-stat" aria-hidden="true">
              <.icon name="hero-play-micro" class="size-3" />{@track.play_count}
            </span>
          </span>
          <span class="music-playing-label">{gettext("Sonando")}</span>
          <span class="music-paused-label">{gettext("En pausa")}</span><span class="music-track-state">{@track.state_label}</span>
        </p>
      </div>
      <span class="music-track-duration">{@track.duration}</span>
      <.track_actions
        track={@track}
        browse_kind={@browse_kind}
        album_id={@album_id}
        active_library_id={@active_library_id}
        admin?={@admin?}
      />
    </article>
    """
  end

  attr :track, :any, required: true
  attr :browse_kind, :atom, required: true
  attr :album_id, :integer, default: nil
  attr :active_library_id, :integer, default: nil
  attr :admin?, :boolean, required: true

  defp track_actions(assigns) do
    ~H"""
    <Button.button
      :if={@track.state == :ready}
      type="button"
      variant="ghost"
      size="round"
      data-music-action="append-track"
      data-track-id={@track.track_id}
      data-file-id={@track.id}
      class="music-track-queue text-muted-foreground"
      aria-label={gettext("Añadir %{title} a la cola", title: @track.title)}
      title={gettext("Añadir a la cola")}
    ><.icon name="hero-plus" class="size-5" /></Button.button>
    <.track_menu track={@track} browse_kind={@browse_kind} />
    <Button.button
      :if={@track.state == :ready}
      id={"play-track-#{@track.track_id}"}
      type="button"
      variant="ghost"
      size="round"
      data-music-action="track"
      data-track-id={@track.track_id}
      data-file-id={@track.id}
      data-album-id={@browse_kind == :album && @album_id}
      data-library-id={@browse_kind == :album && @active_library_id}
      class="music-track-play"
      aria-label={gettext("Reproducir %{title}", title: @track.title)}
      title={gettext("Reproducir %{title}", title: @track.title)}
      data-play-label={gettext("Reproducir %{title}", title: @track.title)}
      data-pause-label={gettext("Pausar %{title}", title: @track.title)}
    >
      <.icon name="hero-play-solid" class="music-play-icon size-5" />
      <.icon name="hero-pause-solid" class="music-pause-icon size-5" />
    </Button.button>
    <Button.button
      :if={@admin? && @track.state == :import_failed}
      type="button"
      phx-click="retry-import"
      phx-value-file_id={@track.id}
      variant="outline"
    >{gettext("Reintentar importación")}</Button.button>
    <.link
      :if={@admin? && @track.state == :inspection_failed}
      navigate={~p"/libraries"}
      class={button_variant(%{variant: "outline"})}
    >{gettext("Reanalizar en bibliotecas")}</.link>
    """
  end

  # nil when the server sent no id for the artist or album.
  defp catalog_path(%{artist_id: nil}, :artist), do: nil
  defp catalog_path(%{album_id: nil}, :album), do: nil
  defp catalog_path(track, :artist), do: Paths.artist(library(track), track.artist_id)
  defp catalog_path(track, :album), do: Paths.album(library(track), track.album_id)
  defp library(track), do: %{library_id: track.library_id}

  attr :path, :string, default: nil
  slot :inner_block, required: true

  defp catalog_link(%{path: nil} = assigns), do: ~H"{render_slot(@inner_block)}"

  defp catalog_link(assigns) do
    ~H"""
    <.link patch={@path} class="music-catalog-link">{render_slot(@inner_block)}</.link>
    """
  end

  attr :track, :any, required: true
  attr :browse_kind, :atom, required: true

  defp track_menu(assigns) do
    ~H"""
    <details
      :if={@track.state == :ready}
      class="music-action-menu"
      phx-mounted={JS.ignore_attributes("open")}
    >
      <summary aria-label={gettext("Más opciones")} title={gettext("Más opciones")}>
        <.icon name="hero-ellipsis-horizontal" class="size-5" />
      </summary>
      <div class="music-menu-items">
        <Button.button
          type="button"
          variant="ghost"
          data-music-action="play-next"
          data-track-id={@track.track_id}
          data-file-id={@track.id}
          class="w-full justify-start"
          aria-label={gettext("Reproducir %{title} a continuación", title: @track.title)}
          title={gettext("Reproducir a continuación")}
        ><.icon name="hero-forward-solid" class="size-5" />{gettext("Reproducir a continuación")}</Button.button>
        <Button.button
          :if={@browse_kind == :album}
          type="button"
          variant="ghost"
          data-music-action="track-only"
          data-track-id={@track.track_id}
          data-file-id={@track.id}
          class="w-full justify-start"
          aria-label={gettext("Reproducir solo %{title}", title: @track.title)}
          title={gettext("Reproducir solo esta canción")}
        ><.icon name="hero-play-solid" class="size-5" />{gettext("Reproducir solo esta canción")}</Button.button>
        <.link
          :if={@track.artist_id}
          patch={catalog_path(@track, :artist)}
          class={[button_variant(%{variant: "ghost"}), "w-full justify-start"]}
        ><.icon name="hero-user" class="size-5" />{gettext("Ir al artista")}</.link>
        <.link
          :if={@browse_kind != :album && @track.album_id}
          patch={catalog_path(@track, :album)}
          class={[button_variant(%{variant: "ghost"}), "w-full justify-start"]}
        ><.icon name="hero-musical-note" class="size-5" />{gettext("Ir al álbum")}</.link>
        <MediaComponents.download_link
          href={~p"/music/tracks/#{@track.track_id}/media/#{@track.id}?download=1"}
          variant="ghost"
          class="w-full justify-start"
        >{gettext("Descargar")}</MediaComponents.download_link>
      </div>
    </details>
    """
  end
end
