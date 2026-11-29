defmodule BolognesaWeb.Settings.Reducer.ChangePassword do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [put_flash: 3, clear_flash: 1, push_navigate: 2]
  use BolognesaWeb, :verified_routes
  use Gettext, backend: BolognesaWeb.Gettext
  alias Bolognesa.Accounts
  alias BolognesaWeb.Settings.Forms.Password
  alias BolognesaWeb.UserAuth

  @spec call(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def call(socket, params) do
    socket = clear_flash(socket)

    if params["new_password"] == params["new_password_confirmation"],
      do: change(socket, params),
      else:
        assign(socket, :password_form, Password.build(%{new_password_confirmation: "mismatch"}))
  end

  defp change(socket, params) do
    actor = socket.assigns.current_scope.actor

    case Accounts.change_password(
           actor,
           socket.private.session_token,
           params["current_password"],
           params["new_password"]
         ) do
      :ok ->
        # This tab keeps its session, so it stays connected and shows the confirmation.
        UserAuth.disconnect_user(actor.id, socket.transport_pid)

        socket
        |> put_flash(:info, gettext("Contraseña cambiada. Se han cerrado tus otras sesiones."))
        |> push_navigate(to: ~p"/settings")

      {:error, {:invalid, errors}} ->
        assign(socket, :password_form, Password.build(errors))

      {:error, _} ->
        put_flash(
          socket,
          :error,
          gettext("No se ha podido cambiar la contraseña. Inténtalo de nuevo.")
        )
    end
  end
end
