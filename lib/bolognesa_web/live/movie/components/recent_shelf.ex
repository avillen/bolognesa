defmodule BolognesaWeb.Movie.Components.RecentShelf do
  @moduledoc "Shelf of recently watched movies."
  use BolognesaWeb, :html
  alias BolognesaWeb.MediaComponents

  attr :id, :string,
    default: "movies-recent-shelf",
    doc: "unique when several shelves share a page"

  attr :movies, :list, required: true
  attr :library_params, :map, required: true

  @spec recent_shelf(map()) :: Phoenix.LiveView.Rendered.t()
  def recent_shelf(assigns) do
    ~H"""
    <section id={@id} aria-labelledby={"#{@id}-title"}>
      <h2 id={"#{@id}-title"} class="sr-only">{gettext("Vistas recientemente")}</h2>
      <div class="media-shelf">
        <MediaComponents.shelf_tile
          :for={{movie, index} <- Enum.with_index(@movies)}
          id={"recent-movie-#{movie.id}"}
          title={movie.title}
          navigate={~p"/movies/#{movie.id}?#{@library_params}"}
          art={movie.backdrop_path || movie.poster_path}
          icon="hero-film"
          overview={movie.overview}
          lead?={index == 0}
        >
          <:action :let={class}>
            <.link
              id={"recent-movie-open-#{movie.id}"}
              navigate={~p"/movies/#{movie.id}?#{@library_params}"}
              class={class}
            >
              <.icon name="hero-information-circle" class="size-5" />
              {gettext("Ver ficha")}
            </.link>
          </:action>
        </MediaComponents.shelf_tile>
      </div>
    </section>
    """
  end
end
