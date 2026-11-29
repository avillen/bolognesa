defmodule BolognesaWeb.AdminAccessTest do
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Bolognesa.Accounts

  @admin_routes ["/libraries", "/movies/review", "/series/review"]

  setup do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "access@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("access@example.com", "correct horse battery staple")
    %{token: token}
  end

  test "the administrator reaches every admin screen", %{conn: conn, token: token} do
    conn = init_test_session(conn, user_token: token)

    for route <- @admin_routes do
      assert {:ok, view, _} = live(conn, route)
      render_async(view)
    end
  end

  test "a member is redirected home from every admin screen", %{conn: conn, token: token} do
    conn = log_in_member(conn, token)

    for route <- @admin_routes do
      assert {:error, {:redirect, %{to: "/"}}} = live(conn, route)
    end
  end

  test "admin screens keep the account language", %{conn: conn, token: token} do
    {:ok, actor} = Accounts.fetch_authenticated_user(token)
    {:ok, _} = Accounts.update_locale(actor, "en")

    {:ok, view, _} = live(init_test_session(conn, user_token: token), "/libraries")
    render_async(view)
    assert has_element?(view, "#libraries-screen h1", "Libraries")
  end

  test "only the administrator is offered library configuration", %{conn: conn, token: token} do
    {:ok, view, _} = live(init_test_session(conn, user_token: token), "/")
    assert has_element?(view, ".app-nav-secondary a[href='/libraries']")
    assert has_element?(view, "#home-libraries-link")

    {:ok, member_view, _} = live(log_in_member(conn, token), "/")
    assert has_element?(member_view, "#nav-settings")
    refute has_element?(member_view, "a[href='/libraries']")
    refute has_element?(member_view, "#home-libraries-link")
  end
end
