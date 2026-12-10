defmodule BolognesaWeb.Music.Index.Components.Home do
  @moduledoc "Music home with recent listening."
  use BolognesaWeb, :html

  alias BolognesaWeb.DateFormat
  alias BolognesaWeb.MediaComponents
  alias BolognesaWeb.Music.Index.Components.Artwork
  alias BolognesaWeb.Music.Index.Paths

  attr :albums, :list, required: true
  attr :status, :atom, required: true
  attr :library_params, :map, required: true
  attr :library_id, :integer, default: nil

  @spec home(map()) :: Phoenix.LiveView.Rendered.t()
  def home(assigns) do
    ~H"""
    <section id="music-last-listened" aria-labelledby="music-last-listened-title">
      <div class="recent-section-heading">
        <h2 id="music-last-listened-title">
          {gettext("Últimos discos escuchados")}
        </h2>
        <p>{gettext("Vuelve a lo que te apetezca")}</p>
      </div>
      <p :if={@status == :loading} role="status" class="music-feedback">
        {gettext("Cargando últimas escuchas…")}
      </p>
      <p :if={@status == :empty} id="music-last-listened-empty" class="music-feedback">
        {gettext("Todavía no has escuchado ningún álbum.")}
      </p>
      <MediaComponents.retry_alert
        :if={@status == :error}
        id="music-last-listened-error"
        retry="retry-last-listened"
      >
        <p>{gettext("No se pudieron cargar las últimas escuchas.")}</p>
      </MediaComponents.retry_alert>
      <div :if={@status == :ready} class="music-recent-grid">
        <.recent_album_card
          :for={album <- @albums}
          album={album}
          library_params={@library_params}
          library_id={@library_id}
        />
      </div>
    </section>
    """
  end

  attr :album, :any, required: true
  attr :library_params, :map, required: true
  attr :library_id, :integer, default: nil

  attr :open, :atom,
    values: [:patch, :navigate],
    default: :patch,
    doc: "`:navigate` when the card is outside the music LiveView"

  @spec recent_album_card(map()) :: Phoenix.LiveView.Rendered.t()
  def recent_album_card(assigns) do
    ~H"""
    <Card.card
      tag="article"
      id={"recent-album-#{@album.id}"}
      class="music-recent-card transition-colors hover:border-border-strong hover:bg-secondary/60 motion-reduce:transition-none"
    >
      <.link
        class="music-recent-heading recent-album-open"
        {%{@open => Paths.album(@library_params, @album.id)}}
        aria-label={gettext("Ver %{title}", title: @album.title)}
      >
        <Artwork.artwork id={@album.id} title={@album.title} />
        <div class="music-recent-copy">
          <h3>{@album.title}</h3>
          <p :if={@album.artist}>{@album.artist}</p>
        </div>
      </.link>
      <div class="music-recent-footer">
        <div class="music-recent-meta">
          <p class="music-recent-track">
            {gettext("Última canción escuchada:")} <strong>{@album.track_title}</strong>
          </p>
          <p class="music-recent-date">
            <span class="music-stat">
              <span aria-hidden="true"><.icon name="hero-clock-micro" class="size-3" /></span>
              <span class="sr-only">{gettext("Última reproducción:")}</span>
              <time datetime={DateTime.to_iso8601(@album.last_played_at)}>
                {DateFormat.date(@album.last_played_at)}
              </time>
            </span>
          </p>
          <p :if={!@album.track_available?} class="text-sm text-muted">
            {gettext("La última canción ya no está disponible. Abre el álbum para elegir otra.")}
          </p>
        </div>
        <div class="music-recent-actions">
          <Button.button
            :if={!@album.restart?}
            id={"recent-continue-#{@album.id}"}
            type="button"
            data-music-action="resume-album"
            data-album-id={@album.id}
            data-library-id={@library_id}
            data-track-id={@album.track_id}
            data-file-id={@album.file_id}
            disabled={!@album.track_available?}
            aria-label={gettext("Continuar %{title}", title: @album.title)}
            variant="play"
            size="round"
          ><.icon name="hero-play-solid" class="size-5" /><span class="sr-only">{gettext("Continuar")}</span></Button.button>
          <Button.button
            id={"recent-play-#{@album.id}"}
            type="button"
            data-music-action="album"
            data-album-id={@album.id}
            data-library-id={@library_id}
            aria-label={gettext("Reproducir %{title} de nuevo", title: @album.title)}
            variant={if @album.restart?, do: "play", else: "outline"}
            size="round"
          ><.icon
            name={if @album.restart?, do: "hero-play-solid", else: "hero-arrow-uturn-left"}
            class="size-5"
          /><span class="sr-only">{gettext("Reproducir de nuevo")}</span></Button.button>
        </div>
      </div>
    </Card.card>
    """
  end
end
