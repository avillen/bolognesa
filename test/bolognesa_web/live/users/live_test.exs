defmodule BolognesaWeb.Users.LiveTest do
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  alias Bolognesa.Accounts
  alias BolognesaWeb.Endpoint

  @password "correct horse battery staple"

  setup %{conn: conn} do
    {:ok, admin} =
      Accounts.install_admin(%{name: "Ada", email: "ada@example.com", password: @password})

    {:ok, token} = Accounts.start_session("ada@example.com", @password)
    %{conn: init_test_session(conn, user_token: token), admin: admin}
  end

  test "the administrator creates a member and sees the password only once", %{conn: conn} do
    # Same live_session as the rest of the app: navigating must not reload the page (ADR 0027).
    {:ok, settings, _} = live(conn, "/settings")

    assert {:error, {:live_redirect, %{to: "/users"}}} =
             settings |> element("#nav-users") |> render_click()

    {:ok, view, _} = live(conn, "/users")
    assert has_element?(view, "#nav-users[aria-current=page]")

    view
    |> form("#member-form", member: %{name: "Bea", email: " BEA@example.com"})
    |> render_submit()

    password = view |> element("#generated-password-value") |> render() |> password_text()
    assert {:ok, _} = Accounts.start_session("bea@example.com", password)
    assert has_element?(view, "#users li", "bea@example.com")

    {:ok, reloaded, html} = live(conn, "/users")
    refute html =~ password
    refute has_element?(reloaded, "#generated-password")
  end

  test "the users screen keeps the account language", %{conn: conn, admin: admin} do
    {:ok, _} = Accounts.update_locale(admin, "en")

    {:ok, view, _} = conn |> put_req_header("accept-language", "es") |> live("/users")
    assert has_element?(view, "#users-screen h1", "Users")
  end

  test "a duplicate email is shown on the form", %{conn: conn} do
    {:ok, view, _} = live(conn, "/users")

    html =
      view
      |> form("#member-form", member: %{name: "Other", email: "ada@example.com"})
      |> render_submit()

    assert html =~ "ya está en uso"
    refute has_element?(view, "#generated-password")
  end

  test "resetting and deleting need confirmation and disconnect the member's tabs", %{
    conn: conn,
    admin: admin
  } do
    {:ok, {member, old_password}} =
      Accounts.create_member(admin, %{name: "Bea", email: "bea@example.com"})

    {:ok, view, _} = live(conn, "/users")
    refute has_element?(view, "#reset-password-#{admin.id}")
    refute has_element?(view, "#delete-#{admin.id}")

    Endpoint.subscribe("users_sessions:#{member.id}")

    view |> element("#reset-password-#{member.id}") |> render_click()
    view |> element("#cancel-confirm-#{member.id}") |> render_click()
    refute_received %Phoenix.Socket.Broadcast{}
    assert {:ok, _} = Accounts.start_session("bea@example.com", old_password)

    view |> element("#reset-password-#{member.id}") |> render_click()
    view |> element("#confirm-reset-#{member.id}") |> render_click()
    assert_receive %Phoenix.Socket.Broadcast{event: "disconnect"}
    password = view |> element("#generated-password-value") |> render() |> password_text()
    refute password == old_password
    assert {:ok, _} = Accounts.start_session("bea@example.com", password)

    view |> element("#delete-#{member.id}") |> render_click()
    view |> element("#cancel-confirm-#{member.id}") |> render_click()
    assert has_element?(view, "#user-#{member.id}")

    view |> element("#delete-#{member.id}") |> render_click()
    view |> element("#confirm-delete-#{member.id}") |> render_click()
    assert_receive %Phoenix.Socket.Broadcast{event: "disconnect"}
    refute has_element?(view, "#user-#{member.id}")
    assert {:error, :invalid_credentials} = Accounts.start_session("bea@example.com", password)
  end

  test "members are redirected away and do not see the navigation link", %{admin: admin} do
    {:ok, {_member, password}} =
      Accounts.create_member(admin, %{name: "Bea", email: "bea@example.com"})

    {:ok, token} = Accounts.start_session("bea@example.com", password)
    conn = init_test_session(build_conn(), user_token: token)

    assert {:error, {:redirect, %{to: "/"}}} = live(conn, "/users")

    {:ok, view, _} = live(conn, "/settings")
    refute has_element?(view, "#nav-users")
  end

  defp password_text(html),
    do: html |> LazyHTML.from_fragment() |> LazyHTML.text() |> String.trim()
end
