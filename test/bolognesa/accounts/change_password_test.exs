defmodule Bolognesa.Accounts.ChangePasswordTest do
  use Bolognesa.DataCase, async: true
  import ExUnit.CaptureLog

  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.SessionToken
  alias Bolognesa.Accounts.Infrastructure.Repositories.EctoUserRepository

  @password "correct horse battery staple"
  @new_password "another long enough password"

  setup do
    {:ok, admin} =
      Accounts.install_admin(%{name: "Ada", email: "ada@example.com", password: @password})

    {:ok, token} = Accounts.start_session("ada@example.com", @password)
    %{admin: admin, token: token}
  end

  test "replaces the password and keeps only the current session", %{
    admin: admin,
    token: token
  } do
    {:ok, other} = Accounts.start_session("ada@example.com", @password)

    assert :ok = Accounts.change_password(admin, token, @password, @new_password)

    assert {:ok, _} = Accounts.fetch_authenticated_user(token)
    assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(other)
    assert {:error, :invalid_credentials} = Accounts.start_session("ada@example.com", @password)
    assert {:ok, _} = Accounts.start_session("ada@example.com", @new_password)
  end

  test "accepts a new password of 8 bytes", %{admin: admin, token: token} do
    assert :ok = Accounts.change_password(admin, token, @password, "12345678")
    assert {:ok, _} = Accounts.start_session("ada@example.com", "12345678")
  end

  test "a member changes their own password without touching other accounts", %{
    admin: admin,
    token: admin_token
  } do
    {:ok, {member, generated}} =
      Accounts.create_member(admin, %{name: "Bea", email: "bea@example.com"})

    {:ok, token} = Accounts.start_session(member.email, generated)
    {:ok, actor} = Accounts.fetch_authenticated_user(token)

    assert :ok = Accounts.change_password(actor, token, generated, @new_password)

    assert {:ok, _} = Accounts.start_session(member.email, @new_password)
    assert {:ok, _} = Accounts.fetch_authenticated_user(admin_token)
    assert {:ok, _} = Accounts.start_session("ada@example.com", @password)
  end

  test "a wrong current password or an invalid new one changes nothing", %{
    admin: admin,
    token: token
  } do
    {:ok, other} = Accounts.start_session("ada@example.com", @password)

    for current <- ["wrong password here", "", @password <> <<0>>, String.duplicate("a", 73), nil] do
      assert {:error, {:invalid, %{current_password: "invalid"}}} =
               Accounts.change_password(admin, token, current, @new_password)
    end

    for new <- ["1234567", String.duplicate("a", 73), "long enough with" <> <<0>>, nil] do
      assert {:error, {:invalid, %{new_password: "invalid"}}} =
               Accounts.change_password(admin, token, @password, new)
    end

    # The current password is checked first.
    assert {:error, {:invalid, errors}} =
             Accounts.change_password(admin, token, "wrong password here", "short")

    assert errors == %{current_password: "invalid"}
    assert {:ok, _} = Accounts.fetch_authenticated_user(other)
    assert {:ok, _} = Accounts.start_session("ada@example.com", @password)
  end

  test "anonymous callers and missing session tokens are forbidden", %{
    admin: admin,
    token: token
  } do
    assert {:error, :forbidden} = Accounts.change_password(nil, token, @password, @new_password)
    assert {:error, :forbidden} = Accounts.change_password(admin, nil, @password, @new_password)
    assert {:ok, _} = Accounts.start_session("ada@example.com", @password)
  end

  test "an actor whose email belongs to another account changes nothing", %{
    admin: admin,
    token: token
  } do
    stale = %{admin | id: admin.id + 1}

    assert {:error, {:invalid, %{current_password: "invalid"}}} =
             Accounts.change_password(stale, token, @password, @new_password)

    assert {:ok, _} = Accounts.start_session("ada@example.com", @password)
  end

  test "a hash replaced after verification is not overwritten", %{admin: admin, token: token} do
    {:ok, other} = Accounts.start_session("ada@example.com", @password)
    {:ok, token_hash} = SessionToken.decode(token)

    assert {:error, :not_found} =
             EctoUserRepository.replace_own_password(admin.id, "stale", "new", token_hash)

    assert {:ok, _} = Accounts.fetch_authenticated_user(other)
    assert {:ok, _} = Accounts.start_session("ada@example.com", @password)
  end

  test "neither password reaches the log", %{admin: admin, token: token} do
    # The test config logs at :warning; Ecto and event logs are emitted at lower levels.
    Logger.put_process_level(self(), :debug)

    log =
      capture_log([level: :debug], fn ->
        {:error, _} = Accounts.change_password(admin, token, @new_password, @password)
        :ok = Accounts.change_password(admin, token, @password, @new_password)
      end)

    refute log =~ @password
    refute log =~ @new_password
  end
end
