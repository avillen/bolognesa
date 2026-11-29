defmodule BolognesaWeb do
  @moduledoc """
  The entrypoint for defining your web interface, such
  as controllers, components, channels, and so on.

  This can be used in your application as:

      use BolognesaWeb, :controller
      use BolognesaWeb, :html

  The definitions below will be executed for every controller,
  component, etc, so keep them short and clean, focused
  on imports, uses and aliases.

  Do NOT define functions inside the quoted expressions
  below. Instead, define additional modules and import
  those modules here.
  """

  @spec static_paths() :: [String.t()]
  def static_paths, do: ~w(assets fonts images favicon.ico robots.txt)

  @spec router() :: Macro.t()
  def router do
    quote do
      use Phoenix.Router, helpers: false

      # Import common connection and controller functions to use in pipelines
      import Plug.Conn
      import Phoenix.Controller
      import Phoenix.LiveView.Router
    end
  end

  @spec channel() :: Macro.t()
  def channel do
    quote do
      use Phoenix.Channel
    end
  end

  @spec controller() :: Macro.t()
  def controller do
    quote do
      use Phoenix.Controller, formats: [:html, :json]

      use Gettext, backend: BolognesaWeb.Gettext

      import Plug.Conn

      unquote(verified_routes())
    end
  end

  @spec live_view(keyword()) :: Macro.t()
  def live_view(options \\ []) do
    quote do
      use Phoenix.LiveView, unquote(options)

      unquote(html_helpers())
    end
  end

  @spec live_component() :: Macro.t()
  def live_component do
    quote do
      use Phoenix.LiveComponent

      unquote(html_helpers())
    end
  end

  @spec html() :: Macro.t()
  def html do
    quote do
      use Phoenix.Component

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [get_csrf_token: 0, view_module: 1, view_template: 1]

      # Include general helpers for rendering HTML
      unquote(html_helpers())
    end
  end

  defp html_helpers do
    quote do
      # Translation
      use Gettext, backend: BolognesaWeb.Gettext

      # HTML escaping functionality
      import Phoenix.HTML
      # Core UI components
      import BolognesaWeb.CoreComponents
      import BolognesaWeb.UserAuth, only: [admin?: 1]
      # Copied SaladUI components; aliased because their names overlap CoreComponents
      import BolognesaWeb.Components.UI.Helpers, only: [button_variant: 1, button_variant: 2]
      alias BolognesaWeb.Components.UI.Alert
      alias BolognesaWeb.Components.UI.Badge
      alias BolognesaWeb.Components.UI.Button
      alias BolognesaWeb.Components.UI.Card

      # Common modules used in templates
      alias BolognesaWeb.Layouts
      alias Phoenix.LiveView.JS

      # Routes generation with the ~p sigil
      unquote(verified_routes())
    end
  end

  @spec verified_routes() :: Macro.t()
  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: BolognesaWeb.Endpoint,
        router: BolognesaWeb.Router,
        statics: BolognesaWeb.static_paths()
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/live_view/etc.
  """
  @spec __using__(atom() | {:live_view, keyword()}) :: Macro.t()
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end

  defmacro __using__({:live_view, options}) when is_list(options) do
    live_view(options)
  end
end
