defmodule Bolognesa.Accounts.SessionTest do
  alias Ecto.Changeset
  use Bolognesa.DataCase, async: false

  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.Persistence.SessionSchema

  alias Bolognesa.Accounts.Domain.Entities.Session
  alias Bolognesa.Accounts.Infrastructure.Repositories.EctoUserRepository

  @password "correct horse battery staple"

  setup do
    {:ok, actor} =
      Accounts.install_admin(%{name: "Ada", email: "ada@example.com", password: @password})

    %{actor: actor}
  end

  test "valid credentials create a random session that resolves to the administrator", %{
    actor: actor
  } do
    assert {:ok, token} = Accounts.start_session(" ADA@Example.COM ", @password)
    assert is_binary(token)
    assert byte_size(token) == 43

    assert {:ok, %AuthenticatedUser{id: actor_id, email: "ada@example.com"}} =
             Accounts.fetch_authenticated_user(token)

    assert actor_id == actor.id
    assert stored = Repo.one!(SessionSchema)
    refute stored.token_hash == token
    refute inspect(stored) =~ token
    assert DateTime.diff(stored.expires_at, stored.inserted_at, :second) == 30 * 24 * 60 * 60
  end

  test "a paired session has the same lifetime and revocation as a password session", %{
    actor: actor
  } do
    assert {:ok, token} = Accounts.start_paired_session(actor.id)
    assert byte_size(token) == 43

    assert {:ok, %AuthenticatedUser{id: actor_id}} = Accounts.fetch_authenticated_user(token)
    assert actor_id == actor.id
    stored = Repo.one!(SessionSchema)
    refute stored.token_hash == token
    assert DateTime.diff(stored.expires_at, stored.inserted_at, :second) == 30 * 24 * 60 * 60

    assert :ok = Accounts.end_session(token)
    assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(token)
  end

  test "persistence preserves the supplied issue and expiry times", %{actor: actor} do
    session = %Session{
      user_id: actor.id,
      token_hash: :crypto.hash(:sha256, "example"),
      issued_at: ~U[2026-01-01 10:00:00.123456Z],
      expires_at: ~U[2026-01-01 11:00:00.123456Z]
    }

    assert :ok = EctoUserRepository.insert_session(session)
    stored = Repo.one!(SessionSchema)
    assert stored.inserted_at == session.issued_at
    assert stored.expires_at == session.expires_at
  end

  test "inserting a session deletes sessions expired at its issue time", %{actor: actor} do
    session = fn hash, issued_at, expires_at ->
      %Session{
        user_id: actor.id,
        token_hash: :crypto.hash(:sha256, hash),
        issued_at: issued_at,
        expires_at: expires_at
      }
    end

    :ok =
      EctoUserRepository.insert_session(
        session.("expired", ~U[2026-01-01 00:00:00.000000Z], ~U[2026-01-02 00:00:00.000000Z])
      )

    :ok =
      EctoUserRepository.insert_session(
        session.("active", ~U[2026-01-01 00:00:00.000000Z], ~U[2026-02-01 00:00:00.000000Z])
      )

    :ok =
      EctoUserRepository.insert_session(
        session.("new", ~U[2026-01-02 00:00:00.000000Z], ~U[2026-02-02 00:00:00.000000Z])
      )

    assert Repo.all(from(s in SessionSchema, select: s.token_hash, order_by: s.expires_at)) ==
             [:crypto.hash(:sha256, "active"), :crypto.hash(:sha256, "new")]
  end

  test "unknown email and wrong password have the same result" do
    assert {:error, :invalid_credentials} =
             Accounts.start_session("missing@example.com", @password)

    assert {:error, :invalid_credentials} =
             Accounts.start_session("ada@example.com", "wrong password")

    assert Repo.aggregate(SessionSchema, :count) == 0
  end

  test "a NUL suffix cannot authenticate as the password prefix" do
    assert {:error, :invalid_credentials} =
             Accounts.start_session("ada@example.com", @password <> "\0suffix")

    assert Repo.aggregate(SessionSchema, :count) == 0
  end

  test "each device has a distinct token and logout revokes only that token" do
    assert {:ok, first} = Accounts.start_session("ada@example.com", @password)
    assert {:ok, second} = Accounts.start_session("ada@example.com", @password)
    assert first != second
    assert :ok = Accounts.end_session(first)
    assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(first)

    assert {:ok, %AuthenticatedUser{email: "ada@example.com"}} =
             Accounts.fetch_authenticated_user(second)
  end

  test "an expired token does not resolve even when its row remains" do
    assert {:ok, token} = Accounts.start_session("ada@example.com", @password)
    session = Repo.one!(SessionSchema)

    session
    |> Changeset.change(expires_at: DateTime.add(DateTime.utc_now(), -1, :second))
    |> Repo.update!()

    assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(token)
  end

  test "malformed and missing tokens never resolve" do
    for token <- [nil, "", "invalid", String.duplicate("!", 43), String.duplicate("a", 1000)] do
      assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(token)
    end
  end

  test "a padded version of a valid token is rejected" do
    assert {:ok, token} = Accounts.start_session("ada@example.com", @password)
    assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(token <> "=")
  end
end
