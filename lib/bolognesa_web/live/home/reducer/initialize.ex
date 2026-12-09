defmodule BolognesaWeb.Home.Reducer.Initialize do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3, to_form: 2]
  alias BolognesaWeb.Home.Reducer.LoadRecent

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    actor = socket.assigns.current_scope.actor

    socket
    |> assign(:page_title, gettext("Inicio"))
    |> assign(:admin_name, actor.name)
    |> assign(:admin_email, actor.email)
    |> assign(:logout_form, to_form(%{}, as: :logout))
    |> assign(:shelves, %{})
    |> load_shelves()
  end

  defp load_shelves(socket) do
    Enum.reduce(socket.assigns.navigation.libraries, socket, &LoadRecent.call(&2, &1))
  end
end
