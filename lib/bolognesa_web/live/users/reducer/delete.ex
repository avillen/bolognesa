defmodule BolognesaWeb.Users.Reducer.Delete do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [put_flash: 3]
  use Gettext, backend: BolognesaWeb.Gettext
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.User

  @spec call(Phoenix.LiveView.Socket.t(), User.id()) :: Phoenix.LiveView.Socket.t()
  def call(socket, user_id) do
    socket = assign(socket, :delete_target, nil)

    case Accounts.delete_member(socket.assigns.current_scope.actor, user_id) do
      :ok ->
        put_flash(socket, :info, gettext("Usuario borrado."))

      {:error, _} ->
        put_flash(
          socket,
          :error,
          gettext("No se ha podido borrar el usuario. Inténtalo de nuevo.")
        )
    end
  end
end
