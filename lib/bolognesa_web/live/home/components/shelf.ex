defmodule BolognesaWeb.Home.Components.Shelf do
  @moduledoc "One library's recent plays, with its loading, empty and error states."
  use BolognesaWeb, :html
  alias BolognesaWeb.MediaComponents
  alias BolognesaWeb.Movie.Components.RecentShelf, as: MovieShelf
  alias BolognesaWeb.Music.Index.Components.Home, as: MusicHome
  alias BolognesaWeb.Series.Components.RecentShelf, as: SeriesShelf

  attr :library, :map, required: true, doc: "`%{id, name, content_type}`"
  attr :shelf, :map, required: true, doc: "`%{status, items}`"

  @spec shelf(map()) :: Phoenix.LiveView.Rendered.t()
  def shelf(assigns) do
    assigns = assign(assigns, :params, %{library_id: assigns.library.id})

    ~H"""
    <section id={"home-shelf-#{@library.id}"} aria-labelledby={"home-shelf-#{@library.id}-title"}>
      <div class="recent-section-heading mb-4">
        <div class="flex flex-wrap items-baseline gap-x-5">
          <h2 id={"home-shelf-#{@library.id}-title"}>{@library.name}</h2>
          <.link
            id={"home-shelf-#{@library.id}-all"}
            navigate={section_path(@library, @params)}
            class="inline-flex min-h-11 items-center text-sm text-muted hover:text-accent-soft"
          >
            {gettext("Ver todo")}
          </.link>
        </div>
        <p id={"home-shelf-#{@library.id}-subtitle"}>{subtitle(@library)}</p>
      </div>
      <p :if={@shelf.status == :loading} role="status" class="text-muted">
        {gettext("Cargando…")}
      </p>
      <p
        :if={@shelf.status == :empty}
        id={"home-shelf-#{@library.id}-empty"}
        class="rounded-md border border-dashed border-border p-4 text-sm text-muted"
      >
        {gettext("Todavía no has reproducido nada en esta biblioteca.")}
      </p>
      <MediaComponents.retry_alert
        :if={@shelf.status == :error}
        id={"home-shelf-#{@library.id}-error"}
        retry={JS.push("retry-recent", value: %{"library-id" => @library.id})}
      >
        {gettext("No se pudo cargar esta biblioteca.")}
      </MediaComponents.retry_alert>
      <.items
        :if={@shelf.status == :ready}
        library={@library}
        items={@shelf.items}
        params={@params}
      />
    </section>
    """
  end

  defp items(%{library: %{content_type: :movie}} = assigns) do
    ~H"""
    <MovieShelf.recent_shelf
      id={"home-shelf-#{@library.id}-movies"}
      movies={@items}
      heading="h3"
      library_params={@params}
    />
    """
  end

  defp items(%{library: %{content_type: :series}} = assigns) do
    ~H"""
    <SeriesShelf.recent_shelf
      id={"home-shelf-#{@library.id}-series"}
      recent={@items}
      heading="h3"
      series_params={@params}
    />
    """
  end

  defp items(%{library: %{content_type: :music}} = assigns) do
    ~H"""
    <div id={"home-shelf-#{@library.id}-music"} phx-hook="MusicActions" class="music-recent-grid">
      <MusicHome.recent_album_card
        :for={album <- @items}
        album={album}
        library_params={@params}
        library_id={@library.id}
        open={:navigate}
      />
    </div>
    """
  end

  defp subtitle(%{content_type: :movie}), do: gettext("Vistas recientemente")
  defp subtitle(%{content_type: :series}), do: gettext("Seguir viendo")
  defp subtitle(%{content_type: :music}), do: gettext("Últimos discos escuchados")

  defp section_path(%{content_type: :movie}, params), do: ~p"/movies?#{params}"
  defp section_path(%{content_type: :series}, params), do: ~p"/series?#{params}"
  defp section_path(%{content_type: :music}, params), do: ~p"/music?#{params}"
end
