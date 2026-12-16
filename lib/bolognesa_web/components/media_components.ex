defmodule BolognesaWeb.MediaComponents do
  @moduledoc "Presentation shared by movie, series, episode and music screens."
  use BolognesaWeb, :html

  alias BolognesaWeb.DateFormat

  @doc "URL of a TMDB image `path` at `size` (such as `w342`), or `nil` without a path."
  @spec tmdb_image_url(String.t() | nil, String.t()) :: String.t() | nil
  def tmdb_image_url(nil, _size), do: nil
  def tmdb_image_url(path, size), do: "https://image.tmdb.org/t/p/#{size}#{path}"

  attr :href, :string, required: true
  attr :variant, :string, default: "outline"
  attr :size, :string
  attr :shape, :string
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  @doc "Link to a media URL that saves a file on the device."
  @spec download_link(map()) :: Phoenix.LiveView.Rendered.t()
  def download_link(assigns) do
    ~H"""
    <a
      href={@href}
      download
      class={[button_variant(Map.take(assigns, [:variant, :size, :shape])), @class]}
      {@rest}
    >
      <.icon name="hero-arrow-down-tray" class="size-5" />{render_slot(@inner_block)}
    </a>
    """
  end

  attr :id, :string, required: true
  attr :text, :string, required: true

  @spec synopsis(map()) :: Phoenix.LiveView.Rendered.t()
  def synopsis(assigns) do
    ~H"""
    <details
      id={@id}
      class="media-expandable-synopsis"
      phx-hook="ExpandableSynopsis"
      phx-mounted={JS.ignore_attributes("open")}
    >
      <summary>
        <span class="media-expandable-synopsis-text">{@text}</span>
        <span class="media-read-more">{gettext("Leer más")}</span>
        <span class="media-read-less">{gettext("Leer menos")}</span>
      </summary>
    </details>
    """
  end

  attr :id, :string, required: true

  attr :watched_at, :any,
    default: nil,
    doc: "DateTime of the latest viewing, or nil when unwatched"

  attr :play_count, :integer, default: 0, doc: "Observed plays, shown even when unwatched"
  attr :class, :string, default: nil

  @spec watched_state(map()) :: Phoenix.LiveView.Rendered.t()
  def watched_state(assigns) do
    ~H"""
    <p :if={@watched_at || @play_count > 0} id={@id} class={["text-xs text-muted", @class]}>
      <span :if={@watched_at}>
        {gettext("Visto")} ·
        <time datetime={Date.to_iso8601(@watched_at)}>{DateFormat.date(@watched_at)}</time>
      </span>
      <span :if={@play_count > 0} id={"#{@id}-play-count"}>
        {if @watched_at, do: "· "}{ngettext(
          "%{count} reproducción",
          "%{count} reproducciones",
          @play_count
        )}
      </span>
    </p>
    """
  end

  attr :id, :string, required: true, doc: "id of the navigation"
  attr :back_id, :string, required: true, doc: "id of the arrow link to the last segment"

  attr :segments, :list,
    required: true,
    doc:
      "parent screens, outermost first, as `%{to: path, label: text}` (optional `:id`, `:truncate?`)"

  @doc "Path to the parent screens of a detail page; the current page is its heading."
  @spec detail_trail(map()) :: Phoenix.LiveView.Rendered.t()
  def detail_trail(assigns) do
    ~H"""
    <nav id={@id} class="detail-trail" aria-label={gettext("Ruta de navegación")}>
      <.link
        id={@back_id}
        class="detail-trail-back"
        navigate={List.last(@segments).to}
        aria-label={gettext("← %{title}", title: List.last(@segments).label)}
      ><span aria-hidden="true">←</span></.link>
      <%= for {segment, index} <- Enum.with_index(@segments) do %>
        <span :if={index > 0} aria-hidden="true">/</span>
        <.link
          id={segment[:id]}
          class={["detail-trail-segment", segment[:truncate?] && "is-truncated"]}
          title={segment[:truncate?] && segment.label}
          navigate={segment.to}
        >{segment.label}</.link>
      <% end %>
    </nav>
    """
  end

  attr :id, :string, required: true
  attr :watched?, :boolean, required: true

  @spec watched_action(map()) :: Phoenix.LiveView.Rendered.t()
  def watched_action(assigns) do
    ~H"""
    <Button.button
      id={@id}
      type="button"
      phx-click={if @watched?, do: "unmark_watched", else: "mark_watched"}
      variant="outline"
      class="watched-toggle"
      aria-pressed={to_string(@watched?)}
      aria-label={
        if @watched?,
          do: gettext("Marcar como no visto"),
          else: gettext("Marcar como visto")
      }
    >
      <.icon name="hero-check" class="size-4" />
      <span class="watched-toggle-label">{gettext("Visto")}</span>
    </Button.button>
    """
  end

  attr :title, :string, required: true
  attr :form, Phoenix.HTML.Form, required: true
  attr :search_id, :string, required: true
  attr :search_label, :string, required: true
  attr :options_id, :string, required: true

  attr :admin?, :boolean,
    required: true,
    doc: "whether to show the library options menu, whose entries are admin-only"

  slot :inner_block, required: true, doc: "the links inside the library options menu"

  @spec catalog_header(map()) :: Phoenix.LiveView.Rendered.t()
  def catalog_header(assigns) do
    ~H"""
    <header class="media-index-heading">
      <h1 class="media-index-title">{@title}</h1>
      <.form
        for={@form}
        id={@search_id}
        phx-change="search"
        phx-submit="search"
        class="media-search-form"
      >
        <div class="media-search-field">
          <.icon name="hero-magnifying-glass" class="size-5 text-muted" />
          <.input
            field={@form[:query]}
            phx-debounce="300"
            type="search"
            label={@search_label}
            placeholder={gettext("Buscar por título…")}
            class="media-search-input"
          />
        </div>
        <Button.button
          type="submit"
          variant="ghost"
          class="px-3 text-muted-foreground"
          aria-label={@search_label}
        >
          <.icon name="hero-arrow-turn-down-left" class="size-5 sm:hidden" />
          <span class="hidden sm:inline">{gettext("Buscar")}</span>
        </Button.button>
      </.form>
      <details :if={@admin?} id={@options_id} class="media-library-options">
        <summary
          aria-label={gettext("Opciones de biblioteca")}
          class={
            button_variant(
              %{variant: "subtle", size: "icon"},
              "list-none in-open:bg-secondary in-open:text-secondary-foreground [&::-webkit-details-marker]:hidden"
            )
          }
        >
          <.icon name="hero-ellipsis-horizontal" class="size-5" />
        </summary>
        <div class="media-options-menu">
          {render_slot(@inner_block)}
        </div>
      </details>
    </header>
    """
  end

  attr :id, :string, required: true
  attr :class, :string, default: nil
  attr :title, :string, required: true
  attr :navigate, :string, required: true, doc: "path of the title's page"
  attr :link_id, :string, default: nil
  attr :poster_path, :string, default: nil, doc: "TMDB poster path"
  attr :poster_id, :string, required: true
  attr :poster_size, :string, default: "w342", doc: "TMDB image size"
  attr :icon, :string, required: true, doc: "placeholder shown without art"
  attr :year, :integer, default: nil
  slot :badge, doc: "a label over the poster, such as the watched state"
  slot :inner_block, doc: "details below the title"

  @doc "Poster card of a movie or series catalog listing."
  @spec poster_card(map()) :: Phoenix.LiveView.Rendered.t()
  def poster_card(assigns) do
    ~H"""
    <article id={@id} class={["poster-card", @class]}>
      <.link navigate={@navigate} id={@link_id} class="media-catalog-link">
        <div class="poster-art media-poster-art">
          <div class="media-art-fallback" aria-hidden="true">
            <.icon name={@icon} class="size-9" />
            <span>{@title}</span>
          </div>
          <img
            :if={@poster_path}
            id={@poster_id}
            phx-hook="ImageFallback"
            phx-update="ignore"
            src={tmdb_image_url(@poster_path, @poster_size)}
            alt={gettext("Cartel de %{value0}", value0: @title)}
            loading="lazy"
            class="absolute inset-0 size-full object-cover"
          />
          {render_slot(@badge)}
          <span class="media-year">{@year || gettext("Año desconocido")}</span>
        </div>
        <div class="pt-4">
          <h2 class="text-base font-semibold leading-snug text-ink">{@title}</h2>
          {render_slot(@inner_block)}
        </div>
      </.link>
    </article>
    """
  end

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :navigate, :string, required: true, doc: "path of the title's page"
  attr :art, :string, default: nil, doc: "TMDB backdrop or poster path"
  attr :icon, :string, required: true, doc: "placeholder shown without art"
  attr :overview, :string, default: nil, doc: "synopsis shown only on the lead tile"
  attr :lead?, :boolean, default: false

  slot :action,
    required: true,
    doc: "the tile action; receives the class that fits the tile size"

  @doc "Landscape tile of the recently watched marquee; the first one leads with its synopsis."
  @spec shelf_tile(map()) :: Phoenix.LiveView.Rendered.t()
  def shelf_tile(assigns) do
    ~H"""
    <article id={@id} class={["media-shelf-tile", @lead? && "is-lead"]}>
      <div class="media-shelf-art" aria-hidden="true">
        <.icon name={@icon} class="size-8" />
        <img
          :if={@art}
          id={"#{@id}-art"}
          phx-hook="ImageFallback"
          phx-update="ignore"
          src={tmdb_image_url(@art, if(@lead?, do: "w1280", else: "w780"))}
          alt=""
          loading="lazy"
        />
      </div>
      <div class="media-shelf-copy">
        <h3><.link navigate={@navigate}>{@title}</.link></h3>
        <p :if={@lead? && @overview} class="media-shelf-overview">{@overview}</p>
        {render_slot(
          @action,
          if(@lead?, do: button_variant(%{}, "mt-5"), else: "media-shelf-action")
        )}
      </div>
    </article>
    """
  end

  attr :id, :string, default: nil
  attr :retry, :string, default: nil, doc: "the event the retry button pushes"
  attr :patch, :string, default: nil, doc: "path to patch to instead of `retry`"
  slot :inner_block, required: true

  @spec retry_alert(map()) :: Phoenix.LiveView.Rendered.t()
  def retry_alert(assigns) do
    ~H"""
    <Alert.alert
      id={@id}
      variant="destructive"
      class="flex flex-wrap items-center justify-between gap-3"
    >
      {render_slot(@inner_block)}
      <.link :if={@patch} patch={@patch} class={button_variant(%{variant: "outline"})}>
        {gettext("Reintentar")}
      </.link>
      <Button.button :if={!@patch} type="button" phx-click={@retry} variant="outline">
        {gettext("Reintentar")}
      </Button.button>
    </Alert.alert>
    """
  end

  attr :id, :string,
    required: true,
    doc: "prefix for the nav (`<id>-pagination`) and link (`<id>-previous`, `<id>-next`) ids"

  attr :label, :string, required: true, doc: "accessible name of the nav"
  attr :page, :integer, required: true
  attr :page_size, :integer, required: true

  attr :total, :integer,
    default: nil,
    doc: "exact item count of a counted listing; pass exactly one of `total` or `has_next`"

  attr :has_next, :boolean,
    default: nil,
    doc: "whether an uncounted listing has a next page; pass exactly one of `total` or `has_next`"

  attr :path, :any, required: true, doc: "function from a page number to its patch path"

  @spec pagination(map()) :: Phoenix.LiveView.Rendered.t()
  def pagination(assigns) do
    {visible?, next?} = page_links(assigns)
    assigns = assign(assigns, visible?: visible?, next?: next?)

    ~H"""
    <nav
      :if={@visible?}
      id={"#{@id}-pagination"}
      aria-label={@label}
      class="flex flex-wrap items-center justify-center gap-3"
    >
      <.link
        :if={@page > 1}
        id={"#{@id}-previous"}
        patch={@path.(@page - 1)}
        class={button_variant(%{variant: "outline", shape: "pill"})}
      ><.icon name="hero-chevron-left" class="size-4" />{gettext("Anterior")}</.link>
      <span class="text-sm text-muted tabular-nums">{gettext("Página %{page}", page: @page)}</span>
      <.link
        :if={@next?}
        id={"#{@id}-next"}
        patch={@path.(@page + 1)}
        class={button_variant(%{variant: "outline", shape: "pill"})}
      >{gettext("Siguiente")}<.icon name="hero-chevron-right" class="size-4" /></.link>
    </nav>
    """
  end

  # Explicit contracts: comparing an integer with a missing (nil) extent would be truthy.
  defp page_links(%{total: total, has_next: nil, page: page, page_size: size})
       when is_integer(total),
       do: {total > size, page * size < total}

  # Uncounted: a deep page past the end still offers Previous.
  defp page_links(%{total: nil, has_next: has_next, page: page}) when is_boolean(has_next),
    do: {page > 1 or has_next, has_next}

  defp page_links(_assigns),
    do: raise(ArgumentError, "pagination needs an integer total or a boolean has_next")
end
