defmodule BolognesaWeb.Login.LiveTest do
  alias Phoenix.LiveViewTest
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Bolognesa.Accounts
  alias BolognesaWeb.DevicePairing

  test "the login screen posts credentials through a browser form", %{conn: conn} do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "ada@example.com",
        password: "correct horse battery staple"
      })

    {:ok, view, _html} = live(conn, ~p"/login")
    assert has_element?(view, "#login-form[action='/login'][method='post']")
    assert has_element?(view, "#login-email")
    assert has_element?(view, "#login-password")
    refute has_element?(view, "#home-screen")
  end

  test "login leads to setup until the first administrator exists", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/setup"}}} = live(conn, ~p"/login")
  end

  test "an approval from a signed-in device signs this screen in", %{conn: conn} do
    {:ok, actor} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "ada@example.com",
        password: "correct horse battery staple"
      })

    {:ok, view, _html} = live(conn, ~p"/login")
    assert has_element?(view, "#login-pairing-qr svg")
    refute has_element?(view, "#pairing-form")

    send(view.pid, {:approved, actor.id})
    assert has_element?(view, "#pairing-form[phx-trigger-action]")

    conn = view |> form("#pairing-form") |> follow_trigger_action(conn)
    assert redirected_to(conn) == ~p"/"
    assert {:ok, _actor} = Accounts.fetch_authenticated_user(get_session(conn, :user_token))
  end

  test "after rotation only the new pairing code signs this screen in", %{conn: conn} do
    {:ok, actor} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "ada@example.com",
        password: "correct horse battery staple"
      })

    {:ok, view, _html} = live(conn, ~p"/login")
    old_code = pairing_code(view)
    send(view.pid, :rotate_pairing)
    new_code = pairing_code(view)
    assert new_code != old_code

    :ok = DevicePairing.approve(old_code, actor.id)
    refute has_element?(view, "#pairing-form")

    :ok = DevicePairing.approve(new_code, actor.id)
    assert has_element?(view, "#pairing-form[phx-trigger-action]")
  end

  # The code is random and only encoded in the QR image, so read it from the LiveView.
  defp pairing_code(view), do: :sys.get_state(view.pid).socket.assigns.pairing_code
end
