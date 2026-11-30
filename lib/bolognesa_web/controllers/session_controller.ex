defmodule BolognesaWeb.SessionController do
  use BolognesaWeb, :controller

  alias Bolognesa.Accounts
  alias Bolognesa.Playback
  alias BolognesaWeb.DevicePairing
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

  @spec pair(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def pair(conn, %{"token" => pairing_token}) when is_binary(pairing_token) do
    with {:ok, user_id} <- DevicePairing.verify(pairing_token),
         {:ok, token} <- Accounts.start_paired_session(user_id) do
      sign_in(conn, token)
    else
      {:error, :unavailable} ->
        send_resp(conn, 503, gettext("Servicio temporalmente no disponible"))

      {:error, _invalid_or_expired} ->
        reject_pairing(conn)
    end
  end

  def pair(conn, _params), do: reject_pairing(conn)

  defp reject_pairing(conn) do
    conn
    |> put_flash(:error, gettext("El código ha caducado. Escanéalo de nuevo."))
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
