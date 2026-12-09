defmodule BolognesaWeb.LibraryNavigation do
  @moduledoc """
  Load named library navigation at the authenticated LiveView boundary.

  The navigation is one `:navigation` assign that `Layouts.app` receives whole.
  """
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3, update: 3]
  import Phoenix.LiveView, only: [attach_hook: 4, push_navigate: 2, put_flash: 3]
  alias Bolognesa.Libraries
  alias BolognesaWeb.Params
  alias BolognesaWeb.UserAuth

  @typedoc "A library the account can open from the navigation."
  @type library :: %{id: pos_integer(), name: String.t(), content_type: atom()}

  @typedoc "Navigable libraries, a read failure message, and the library the screen shows."
  @type t :: %__MODULE__{
          libraries: [library()],
          error: String.t() | nil,
          active_library_id: pos_integer() | nil
        }

  defstruct libraries: [], error: nil, active_library_id: nil

  @spec on_mount(:default, map(), map(), Phoenix.LiveView.Socket.t()) ::
          {:cont, Phoenix.LiveView.Socket.t()}
  def on_mount(:default, _params, _session, socket) do
    socket =
      socket
      |> assign(:navigation, %__MODULE__{})
      |> assign(:library_name, nil)
      |> assign(:library_params, %{})
      |> refresh()
      |> attach_hook(:library_navigation, :handle_params, &handle_params/3)

    {:cont, socket}
  end

  @spec refresh(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def refresh(socket) do
    case Libraries.list_libraries(socket.assigns.current_scope.actor) do
      {:ok, libraries} ->
        items = Enum.map(libraries, &Map.take(&1, [:id, :name, :content_type]))
        update(socket, :navigation, &%{&1 | libraries: items, error: nil})

      {:error, _} ->
        error = gettext("No se pudieron cargar las bibliotecas. Recarga para reintentar.")
        update(socket, :navigation, &%{&1 | error: error})
    end
  end

  defp handle_params(params, uri, socket) do
    select_library(socket, Map.get(params, "library_id"), URI.parse(uri).path)
  end

  defp select_library(socket, nil, _path) do
    {:cont,
     socket
     |> select(nil)
     |> assign(:library_name, nil)
     |> assign(:library_params, %{})}
  end

  defp select_library(%{assigns: %{navigation: %{error: error}}} = socket, _value, _path)
       when is_binary(error) do
    {:halt, socket |> put_flash(:error, error) |> push_navigate(to: fallback_path(socket))}
  end

  defp select_library(socket, value, path) do
    library = find_library(socket.assigns.navigation.libraries, value)
    apply_selection(socket, library, path)
  end

  defp find_library(libraries, value) do
    id = Params.positive_integer(value)
    id && Enum.find(libraries, &(&1.id == id))
  end

  defp apply_selection(socket, nil, _path),
    do: {:halt, push_navigate(socket, to: fallback_path(socket))}

  defp apply_selection(socket, library, path) do
    if matching_type?(library.content_type, path) do
      {:cont,
       socket
       |> select(library.id)
       |> assign(:library_name, library.name)
       |> assign(:library_params, %{library_id: library.id})}
    else
      {:halt, push_navigate(socket, to: fallback_path(socket))}
    end
  end

  defp select(socket, library_id),
    do: update(socket, :navigation, &%{&1 | active_library_id: library_id})

  defp fallback_path(socket),
    do: if(UserAuth.admin?(socket.assigns.current_scope), do: "/libraries", else: "/")

  defp matching_type?(:music, "/music"), do: true
  defp matching_type?(:movie, "/movies" <> _), do: true
  defp matching_type?(:series, "/series" <> _), do: true
  defp matching_type?(:series, "/episodes/" <> _), do: true
  defp matching_type?(_type, _path), do: false
end
