defmodule BolognesaWeb.Users.Reducer.ResetPassword do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [put_flash: 3]
  use Gettext, backend: BolognesaWeb.Gettext
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.User
  alias BolognesaWeb.UserAuth

  @spec call(Phoenix.LiveView.Socket.t(), User.id()) :: Phoenix.LiveView.Socket.t()
  def call(socket, user_id) do
    case Accounts.reset_member_password(socket.assigns.current_scope.actor, user_id) do
      {:ok, {user, password}} ->
        UserAuth.disconnect_user(user.id)
        assign(socket, :generated, %{name: user.name, email: user.email, password: password})

      {:error, _} ->
        put_flash(
          socket,
          :error,
          gettext("No se ha podido restablecer la contraseña. Inténtalo de nuevo.")
        )
    end
  end
end
