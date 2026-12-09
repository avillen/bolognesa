defmodule BolognesaWeb.Setup.LiveTest do
  alias Phoenix.LiveViewTest
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Bolognesa.Accounts

  @valid %{
    name: "Ada",
    email: "ada@example.com",
    password: "correct horse battery staple",
    password_confirmation: "correct horse battery staple"
  }

  test "an empty installation offers the administrator form", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/setup")
    assert has_element?(view, "#setup-form")
    assert has_element?(view, "#setup-name")
    assert has_element?(view, "#setup-email")
    assert has_element?(view, "#setup-password")
    assert has_element?(view, "#setup-password-confirmation")
  end

  test "invalid input stays on setup and does not create an administrator", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/setup")

    view
    |> form("#setup-form",
      admin: %{name: "", email: "invalid", password: "short", password_confirmation: "different"}
    )
    |> render_change()

    assert has_element?(view, "#setup-form")
    assert {:ok, :open} = Accounts.setup_status()
  end

  test "setup asks for at least 8 bytes", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/setup")
    error = "debe tener entre 8 y 72 bytes"
    short = %{@valid | password: "1234567", password_confirmation: "1234567"}
    enough = %{@valid | password: "12345678", password_confirmation: "12345678"}

    assert view |> form("#setup-form", admin: short) |> render_change() =~ error
    refute view |> form("#setup-form", admin: enough) |> render_change() =~ error
  end

  test "setup rejects a password containing NUL before sending it to the backend", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/setup")
    password = "a\0" <> String.duplicate("b", 11)

    view
    |> form("#setup-form",
      admin: %{
        name: "Ada",
        email: "ada@example.com",
        password: password,
        password_confirmation: password
      }
    )
    |> render_submit()

    assert has_element?(view, "#setup-form")
    assert {:ok, :open} = Accounts.setup_status()
  end

  test "an email the backend rejects is reported as a translated field error", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/setup")

    html =
      view
      |> form("#setup-form", admin: %{@valid | email: "josé@example.com"})
      |> render_submit()

    assert html =~ "no es válido"
    refute html =~ ~r/>\s*invalid\s*</
    assert {:ok, :open} = Accounts.setup_status()
  end

  test "valid setup creates the administrator and closes setup", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/setup")
    view |> form("#setup-form", admin: @valid) |> render_submit()
    assert_redirect(view, "/login")
    assert {:ok, :closed} = Accounts.setup_status()
    assert {:error, {:redirect, %{to: "/login"}}} = live(build_conn(), ~p"/setup")
  end

  test "a stale form cannot create a second administrator", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/setup")

    assert {:ok, _} =
             Accounts.install_admin(%{
               name: "First",
               email: "first@example.com",
               password: "correct horse battery staple"
             })

    view |> form("#setup-form", admin: @valid) |> render_submit()
    assert_redirect(view, "/login")

    assert {:error, :invalid_credentials} =
             Accounts.start_session("ada@example.com", "correct horse battery staple")
  end

  test "a stale form redirects even when its submitted fields are invalid", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/setup")

    assert {:ok, _} =
             Accounts.install_admin(%{
               name: "First",
               email: "first@example.com",
               password: "correct horse battery staple"
             })

    view
    |> form("#setup-form",
      admin: %{name: "", email: "bad", password: "short", password_confirmation: "short"}
    )
    |> render_submit()

    assert_redirect(view, "/login")
  end
end
