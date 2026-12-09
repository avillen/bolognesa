defmodule BolognesaWeb.Pair.LiveTest do
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Bolognesa.Accounts
  alias BolognesaWeb.DevicePairing

  @password "correct horse battery staple"

  setup %{conn: conn} do
    {:ok, actor} =
      Accounts.install_admin(%{name: "Ada", email: "ada@example.com", password: @password})

    {:ok, token} = Accounts.start_session("ada@example.com", @password)
    %{conn: init_test_session(conn, user_token: token), actor: actor}
  end

  test "pairing requires a session" do
    assert redirected_to(get(build_conn(), "/pair/code")) == "/login"
  end

  test "only an explicit confirmation approves the waiting screen", %{conn: conn, actor: actor} do
    code = DevicePairing.new_code()
    :ok = DevicePairing.subscribe(code)

    {:ok, view, _html} = live(conn, ~p"/pair/#{code}")
    refute_received {:approved, _user_id}

    view |> element("#pair-approve") |> render_click()

    assert_receive {:approved, user_id}
    assert user_id == actor.id
    assert has_element?(view, "#pair-approved")
  end

  test "a malformed code goes back home without a confirmation screen", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/"}}} = live(conn, "/pair/not-a-code")
    assert {:error, {:redirect, %{to: "/"}}} = live(conn, "/pair/" <> String.duplicate("a", 200))
  end

  test "codes from new_code/0 are valid" do
    assert DevicePairing.valid_code?(DevicePairing.new_code())
    refute DevicePairing.valid_code?(nil)
  end
end
