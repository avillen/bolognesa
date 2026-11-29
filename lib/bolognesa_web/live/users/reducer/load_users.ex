defmodule BolognesaWeb.Users.Reducer.LoadUsers do
  @moduledoc false
  import Phoenix.Component, only: [assign: 2]
  use Gettext, backend: BolognesaWeb.Gettext
  alias Bolognesa.Accounts

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    case Accounts.list_users(socket.assigns.current_scope.actor) do
      {:ok, users} ->
        assign(socket, users: users, load_error: nil)

      {:error, _} ->
        assign(socket, load_error: gettext("No se han podido cargar los usuarios."))
    end
  end
end
