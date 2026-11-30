defmodule BolognesaWeb.SessionController do
  use BolognesaWeb, :controller

  alias Bolognesa.Accounts
  alias Bolognesa.Playback
  alias BolognesaWeb.UserAuth

  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, %{"login" => %{"email" => email, "password" => password}}) do
    case Accounts.start_session(email, password) do
      {:ok, token} ->
        sign_in(conn, token)

      {:error, :invalid_credentials} ->
        conn
        |> put_flash(:error, gettext("Correo o contraseña incorrectos"))
        |> redirect(to: "/login")

      {:error, :unavailable} ->
        send_resp(conn, 503, gettext("Servicio temporalmente no disponible"))
    end
  end

  def create(conn, _params) do
    conn
    |> put_flash(:error, gettext("Correo o contraseña incorrectos"))
    |> redirect(to: "/login")
  end

  defp sign_in(conn, token) do
    conn
    |> configure_session(renew: true)
    |> put_session(:user_token, token)
    |> put_live_socket_id(token)
    |> redirect(to: "/")
  end

  # A failed lookup only leaves the tabs of this sign-in without remote disconnect.
  defp put_live_socket_id(conn, token) do
    case Accounts.fetch_authenticated_user(token) do
      {:ok, actor} -> put_session(conn, :live_socket_id, UserAuth.live_socket_id(actor.id))
      {:error, _} -> conn
    end
  end

  @spec delete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete(conn, _params) do
    case Accounts.end_session(get_session(conn, :user_token)) do
      :ok ->
        Playback.stop_actor_video_transcode(conn.assigns.current_scope.actor)

        conn
        |> delete_session(:user_token)
        |> configure_session(drop: true)
        |> redirect(to: "/login")

      {:error, :unavailable} ->
        send_resp(conn, 503, gettext("Servicio temporalmente no disponible"))
    end
  end
end
