defmodule BolognesaWeb.Settings.LiveTest do
  alias Phoenix.LiveViewTest
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  alias Bolognesa.Accounts
  alias BolognesaWeb.Endpoint
  alias BolognesaWeb.UserAuth

  @password "correct horse battery staple"
  setup %{conn: conn} do
    {:ok, actor} =
      Accounts.install_admin(%{name: "Ada", email: "ada@example.com", password: @password})

    {:ok, token} = Accounts.start_session("ada@example.com", @password)
    %{conn: init_test_session(conn, user_token: token), actor: actor, token: token}
  end

  test "settings are protected" do
    assert redirected_to(get(build_conn(), "/settings")) == "/login"
  end

  test "the profile shows who is signed in and the sign-out form", %{conn: conn} do
    {:ok, view, _} = live(conn, "/settings")
    assert has_element?(view, "#nav-settings", "Perfil")
    assert has_element?(view, "#profile-name", "Ada")
    assert has_element?(view, "#profile-session", "Sesión iniciada como ada@example.com")
    assert has_element?(view, "#logout-button", "Cerrar sesión")
    assert has_element?(view, "#logout-form[action='/logout']")
    assert has_element?(view, "#logout-form input[name='_method'][value='delete']")
    assert has_element?(view, "#logout-form input[name='_csrf_token']")
  end

  test "saving reloads and applies the account locale", %{conn: conn, token: token} do
    conn = put_req_header(conn, "accept-language", "es")
    {:ok, view, _} = live(conn, "/settings")
    assert has_element?(view, "#nav-settings[aria-current=page]")
    view |> form("#locale-form", preferences: %{locale: "en"}) |> render_submit()
    assert_redirect(view, "/settings")
    assert {:ok, %{locale: "en"}} = Accounts.fetch_authenticated_user(token)
    conn = get(init_test_session(build_conn(), user_token: token), "/settings")

    assert conn
           |> html_response(200)
           |> LazyHTML.from_document()
           |> LazyHTML.filter("html[lang=en]")
           |> Enum.any?()

    {:ok, view, _} = live(recycle(conn), "/settings")
    assert has_element?(view, "#save-locale", "Save")
    view |> form("#locale-form", preferences: %{locale: ""}) |> render_submit()
    assert_redirect(view, "/settings")
    assert {:ok, %{locale: nil}} = Accounts.fetch_authenticated_user(token)
  end

  test "password errors are shown on the form without the typed values", %{conn: conn} do
    {:ok, view, _} = live(conn, "/settings")

    html = change_password(view, "wrong password here", "another long enough password")
    assert html =~ "no es correcta"
    refute html =~ "wrong password here"
    refute html =~ "another long enough password"

    html = change_password(view, @password, "short")
    assert html =~ "debe tener entre 8 y 72 bytes"
    refute html =~ @password
    assert {:ok, _} = Accounts.start_session("ada@example.com", @password)
  end

  test "a confirmation that does not match keeps the password", %{conn: conn, actor: actor} do
    {:ok, view, _} = live(conn, "/settings")
    Endpoint.subscribe(UserAuth.live_socket_id(actor.id))

    html =
      change_password(view, @password, "another long enough password", "a different password")

    assert html =~ "no coincide con la contraseña nueva"
    refute html =~ "another long enough password"
    refute html =~ "a different password"
    refute_received %Phoenix.Socket.Broadcast{}
    assert {:ok, _} = Accounts.start_session("ada@example.com", @password)
  end

  test "changing the password confirms, empties the form and disconnects other tabs", %{
    conn: conn,
    actor: actor,
    token: token
  } do
    {:ok, view, _} = live(conn, "/settings")
    Endpoint.subscribe(UserAuth.live_socket_id(actor.id))

    assert {:ok, view, html} =
             view
             |> change_password(@password, "another long enough password")
             |> follow_redirect(conn, "/settings")

    assert_receive %Phoenix.Socket.Broadcast{event: "disconnect"}
    assert html =~ "Contraseña cambiada."
    refute html =~ @password
    refute html =~ "another long enough password"
    refute html =~ token
    assert has_element?(view, "#current-password")
    assert has_element?(view, "#new-password")
    assert has_element?(view, "#new-password-confirmation")
    assert {:ok, _} = Accounts.fetch_authenticated_user(token)
    assert {:ok, _} = Accounts.start_session("ada@example.com", "another long enough password")
  end

  test "the excluded transport is not disconnected", %{actor: actor} do
    Endpoint.subscribe(UserAuth.live_socket_id(actor.id))
    UserAuth.disconnect_user(actor.id, self())
    refute_received %Phoenix.Socket.Broadcast{}
  end

  test "invalid and manipulated parameters never modify identity", %{conn: conn, token: token} do
    {:ok, view, _} = live(conn, "/settings")

    render_submit(view, "save", %{
      "preferences" => %{"locale" => "fr", "user_id" => "999", "role" => "member"}
    })

    assert has_element?(view, "#locale-form")
    assert {:ok, %{locale: nil, role: :admin}} = Accounts.fetch_authenticated_user(token)
  end

  defp change_password(view, current, new), do: change_password(view, current, new, new)

  defp change_password(view, current, new, confirmation) do
    params = %{
      current_password: current,
      new_password: new,
      new_password_confirmation: confirmation
    }

    view |> form("#password-form", password: params) |> render_submit()
  end
end
