defmodule BolognesaWeb.SessionControllerTest do
  use BolognesaWeb.ConnCase, async: false

  alias Bolognesa.Accounts
  alias Bolognesa.Infrastructure.Persistence.SessionSchema
  alias Bolognesa.Playback.Infrastructure.TranscodeManager
  alias Bolognesa.Repo
  alias BolognesaWeb.DevicePairing
  alias BolognesaWeb.Endpoint
  alias Phoenix.Token

  import Bolognesa.TranscodeFixtures

  @password "correct horse battery staple"

  setup do
    {:ok, actor} =
      Accounts.install_admin(%{name: "Ada", email: "ada@example.com", password: @password})

    %{actor: actor}
  end

  test "valid credentials create a cookie session and reach the protected page", %{
    conn: conn,
    actor: actor
  } do
    conn =
      post(conn, ~p"/login", %{
        "login" => %{"email" => "ada@example.com", "password" => @password}
      })

    assert redirected_to(conn) == ~p"/"
    assert token = get_session(conn, :user_token)
    assert {:ok, _actor} = Accounts.fetch_authenticated_user(token)
    assert get_session(conn, :live_socket_id) == "users_sessions:#{actor.id}"
    assert conn |> recycle() |> get(~p"/") |> html_response(200)
  end

  test "invalid credentials return generic feedback without a session", %{conn: conn} do
    conn =
      post(conn, ~p"/login", %{"login" => %{"email" => "ada@example.com", "password" => "wrong"}})

    assert redirected_to(conn) == ~p"/login"
    assert get_session(conn, :user_token) == nil
    refute get_resp_header(conn, "location") |> Enum.join() =~ "wrong"
  end

  test "logout revokes the current cookie and an old cookie cannot be replayed", %{conn: conn} do
    login =
      post(conn, ~p"/login", %{
        "login" => %{"email" => "ada@example.com", "password" => @password}
      })

    token = get_session(login, :user_token)
    logout = login |> recycle() |> delete(~p"/logout")
    assert redirected_to(logout) == ~p"/login"
    assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(token)
    assert get_session(logout, :user_token) == nil
    assert redirected_to(login |> recycle() |> get(~p"/")) == ~p"/login"
  end

  describe "with a running conversion" do
    setup :transcode_source

    test "logout leaves the conversion of another session of the account running", %{
      conn: conn,
      actor: actor,
      source: source
    } do
      {:ok, other_device} = Accounts.start_session("ada@example.com", @password)

      {:ok, session} =
        TranscodeManager.start(
          actor.id,
          {:movie, 2},
          3,
          source,
          plan(source, :full_conversion),
          0
        )

      login =
        post(conn, ~p"/login", %{
          "login" => %{"email" => "ada@example.com", "password" => @password}
        })

      assert redirected_to(login |> recycle() |> delete(~p"/logout")) == ~p"/login"
      assert {:ok, _actor} = Accounts.fetch_authenticated_user(other_device)
      assert {:ok, ^session} = TranscodeManager.lookup(session.id)
    end
  end

  test "an approved pairing token signs the device in like a password session", %{
    conn: conn,
    actor: actor
  } do
    conn = post(conn, ~p"/login/pair", %{"token" => DevicePairing.sign(actor.id)})

    assert redirected_to(conn) == ~p"/"
    assert token = get_session(conn, :user_token)
    assert {:ok, _actor} = Accounts.fetch_authenticated_user(token)
    assert get_session(conn, :live_socket_id) == "users_sessions:#{actor.id}"

    logout = conn |> recycle() |> delete(~p"/logout")
    assert redirected_to(logout) == ~p"/login"
    assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(token)
  end

  test "an invalid, expired or missing pairing token creates no session", %{actor: actor} do
    signed_at = System.system_time(:second) - 60
    expired = Token.sign(Endpoint, "device pairing", actor.id, signed_at: signed_at)

    for params <- [%{"token" => "invalid"}, %{"token" => expired}, %{}] do
      conn = post(build_conn(), ~p"/login/pair", params)

      assert redirected_to(conn) == ~p"/login"
      assert get_session(conn, :user_token) == nil
    end

    assert Repo.aggregate(SessionSchema, :count) == 0
  end

  test "a pairing token for a member deleted after approval creates no session", %{
    conn: conn,
    actor: actor
  } do
    {:ok, {member, _password}} =
      Accounts.create_member(actor, %{name: "Grace", email: "grace@example.com"})

    pairing_token = DevicePairing.sign(member.id)
    :ok = Accounts.delete_member(actor, member.id)

    conn = post(conn, ~p"/login/pair", %{"token" => pairing_token})

    assert redirected_to(conn) == ~p"/login"
    assert get_session(conn, :user_token) == nil
    assert Repo.aggregate(SessionSchema, :count) == 0
  end
end
