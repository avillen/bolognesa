defmodule BolognesaWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use BolognesaWeb, :html

  alias BolognesaWeb.LibraryNavigation

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :active_section, :atom, default: nil

  attr :navigation, LibraryNavigation,
    default: %LibraryNavigation{},
    doc: "the `:navigation` assign of authenticated screens"

  slot :inner_block, required: true

  @spec app(map()) :: Phoenix.LiveView.Rendered.t()
  def app(assigns) do
    ~H"""
    <div class="app-shell">
      <header class="app-sidebar">
        <.link navigate={~p"/"} class="app-brand">
          <img src={~p"/images/bolognesa-cat.svg"} width="36" height="36" alt="" />
          <span>boloñesa</span>
        </.link>
        <Button.button
          id="app-menu-toggle"
          type="button"
          variant="subtle"
          size="icon"
          class="app-menu-toggle"
          aria-label={gettext("Abrir navegación")}
          aria-controls="app-navigation"
          aria-haspopup="dialog"
          phx-click={JS.dispatch("bolognesa:open-navigation", to: "#app-navigation")}
        >
          <.icon name="hero-bars-3" class="size-5" />
        </Button.button>
        <dialog
          id="app-navigation"
          class="app-navigation-panel"
          phx-hook="NavigationMenu"
          phx-mounted={JS.ignore_attributes("open")}
          aria-label={gettext("Navegación principal")}
        >
          <div class="app-menu-heading">
            <span>{gettext("Tu biblioteca")}</span>
            <Button.button
              id="app-menu-close"
              type="button"
              variant="subtle"
              size="icon"
              class="app-menu-toggle"
              aria-label={gettext("Cerrar navegación")}
              phx-click={JS.dispatch("bolognesa:close-navigation", to: "#app-navigation")}
            >
              <.icon name="hero-x-mark" class="size-5" />
            </Button.button>
          </div>
          <nav
            aria-label={gettext("Navegación principal")}
            class="app-navigation"
            data-nav-zone="sidebar"
          >
            <div class="app-nav-primary">
              <.link
                navigate={~p"/"}
                class={nav_link_class()}
                aria-current={@active_section == :home && "page"}
              >
                <.icon name="hero-home" class="size-5" /> <span>{gettext("Inicio")}</span>
              </.link>
              <.link
                :for={library <- @navigation.libraries}
                id={"nav-library-#{library.id}"}
                navigate={library_path(library)}
                class={nav_link_class()}
                aria-current={@navigation.active_library_id == library.id && "page"}
              >
                <.icon
                  name={library_icon(library.content_type)}
                  class="size-5 shrink-0"
                />
                <span class="min-w-0 break-words">{library.name}</span>
              </.link>
              <p
                :if={@navigation.error}
                id="navigation-error"
                role="alert"
                class="px-3 text-sm text-muted"
              >
                {@navigation.error}
              </p>
            </div>
            <div class="app-nav-secondary">
              <p class="app-nav-caption">{gettext("Mi cuenta")}</p>
              <.link
                :if={admin?(@current_scope)}
                navigate={~p"/libraries"}
                class={nav_link_class()}
                aria-current={@active_section == :libraries && "page"}
              >
                <.icon name="hero-folder" class="size-5" /> <span>{gettext("Bibliotecas")}</span>
              </.link>
              <.link
                :if={admin?(@current_scope)}
                navigate={~p"/users"}
                id="nav-users"
                class={nav_link_class()}
                aria-current={@active_section == :users && "page"}
              >
                <.icon name="hero-users" class="size-5" /> <span>{gettext("Usuarios")}</span>
              </.link>
              <.link
                navigate={~p"/settings"}
                id="nav-settings"
                class={nav_link_class()}
                aria-current={@active_section == :settings && "page"}
              >
                <.icon name="hero-cog-6-tooth" class="size-5" /> <span>{gettext("Ajustes")}</span>
              </.link>
              <.link
                navigate={~p"/about"}
                class={nav_link_class()}
                aria-current={@active_section == :about && "page"}
              >
                <.icon name="hero-information-circle" class="size-5" />
                <span>{gettext("Acerca de")}</span>
              </.link>
            </div>
          </nav>
        </dialog>
        <p class="app-sidebar-note">{gettext("Tu cine, en casa.")}</p>
      </header>
      <main id="app-content" class="app-content" data-nav-zone="content">
        {render_slot(@inner_block)}
      </main>
    </div>

    <.flash_group flash={@flash} />
    """
  end

  # Nav-variant links; aria-current (not a class) drives the active style.
  defp nav_link_class, do: button_variant(%{variant: "nav"}, "app-nav-link w-full")

  defp library_icon(:movie), do: "hero-film"
  defp library_icon(:series), do: "hero-tv"
  defp library_icon(:music), do: "hero-musical-note"

  defp library_path(%{content_type: :music, id: id}), do: ~p"/music?#{%{library_id: id}}"
  defp library_path(%{content_type: :movie, id: id}), do: ~p"/movies?#{%{library_id: id}}"
  defp library_path(%{content_type: :series, id: id}), do: ~p"/series?#{%{library_id: id}}"

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  @spec flash_group(map()) :: Phoenix.LiveView.Rendered.t()
  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end
end
