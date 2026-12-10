defmodule BolognesaWeb.Movie.Components.RecentShelf do
  @moduledoc "Shelf of recently watched movies."
  use BolognesaWeb, :html
  alias BolognesaWeb.MediaComponents

  attr :id, :string,
    default: "movies-recent-shelf",
    doc: "unique when several shelves share a page"

  attr :heading, :string, default: "h2", values: ~w(h2 h3), doc: "level of the hidden title"
  attr :movies, :list, required: true
  attr :library_params, :map, required: true

  @spec recent_shelf(map()) :: Phoenix.LiveView.Rendered.t()
  def recent_shelf(assigns) do
    ~H"""
    <section id={@id} aria-labelledby={"#{@id}-title"}>
      <.dynamic_tag tag_name={@heading} id={"#{@id}-title"} class="sr-only">
        {gettext("Vistas recientemente")}
      </.dynamic_tag>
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
              id={"recent-movie-play-#{movie.id}"}
              navigate={~p"/movies/#{movie.id}?#{Map.put(@library_params, :play, 1)}"}
              class={class}
            >
              <.icon name="hero-play-solid" class="size-5" />
              {gettext("Reproducir")}
            </.link>
          </:action>
        </MediaComponents.shelf_tile>
      </div>
    </section>
    """
  end
end
