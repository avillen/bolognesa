defmodule BolognesaWeb.Music.Index.Components.TrackRow do
  @moduledoc "A track and its available playback actions."
  use BolognesaWeb, :html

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
          <.catalog_link
            id={@track.artist_id}
            params={catalog_params(@track, :artist)}
          >{@track.artist}</.catalog_link>
          <%= if @browse_kind != :album do %>
            ·
            <.catalog_link
              id={@track.album_id}
              params={catalog_params(@track, :album)}
            >{@track.album}</.catalog_link>
          <% end %>
        </p><p class="music-track-meta">
          <span class="music-track-mobile-duration">{@track.duration}</span>
          <span class="music-track-last-played">{@track.last_played}</span>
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

  defp catalog_params(track, :artist),
    do: %{library_id: track.library_id, view: :albums, artist_id: track.artist_id}

  defp catalog_params(track, :album),
    do: %{library_id: track.library_id, view: :album, album_id: track.album_id}

  attr :id, :integer, default: nil
  attr :params, :map, required: true
  slot :inner_block, required: true

  defp catalog_link(%{id: nil} = assigns), do: ~H"{render_slot(@inner_block)}"

  defp catalog_link(assigns) do
    ~H"""
    <.link patch={~p"/music?#{@params}"} class="music-catalog-link">{render_slot(@inner_block)}</.link>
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
          :if={@track.state == :ready}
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
          :if={@browse_kind == :album && @track.state == :ready}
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
          patch={~p"/music?#{catalog_params(@track, :artist)}"}
          class={[button_variant(%{variant: "ghost"}), "w-full justify-start"]}
        ><.icon name="hero-user" class="size-5" />{gettext("Ir al artista")}</.link>
        <.link
          :if={@browse_kind != :album && @track.album_id}
          patch={~p"/music?#{catalog_params(@track, :album)}"}
          class={[button_variant(%{variant: "ghost"}), "w-full justify-start"]}
        ><.icon name="hero-musical-note" class="size-5" />{gettext("Ir al álbum")}</.link>
      </div>
    </details>
    """
  end
end
