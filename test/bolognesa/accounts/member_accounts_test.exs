defmodule Bolognesa.Accounts.MemberAccountsTest do
  use Bolognesa.DataCase, async: true
  import ExUnit.CaptureLog

  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.AccountFields
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Infrastructure.Persistence.MovieWatchedSchema
  alias Bolognesa.Infrastructure.Persistence.SessionSchema
  alias Bolognesa.Infrastructure.Persistence.UserSchema
  alias Bolognesa.Movies

  @password "correct horse battery staple"

  setup do
    {:ok, admin} =
      Accounts.install_admin(%{name: "Ada", email: "ada@example.com", password: @password})

    %{admin: admin}
  end

  test "the administrator creates a member who can sign in with the generated password", %{
    admin: admin
  } do
    assert {:ok, {%User{} = member, password}} =
             Accounts.create_member(admin, %{name: " Bea ", email: "  BEA@Example.COM "})

    assert member.name == "Bea"
    assert member.email == "bea@example.com"
    assert member.role == :member
    assert byte_size(password) == 16
    assert AccountFields.valid_password?(password)

    stored = Repo.get!(UserSchema, member.id)
    assert stored.role == "member"
    refute stored.hashed_password == password
    refute inspect(Repo.all(UserSchema)) =~ password

    assert {:ok, token} = Accounts.start_session(" bea@example.com", password)
    assert {:ok, %{id: id, role: :member}} = Accounts.fetch_authenticated_user(token)
    assert id == member.id
  end

  test "duplicate and invalid emails are form errors", %{admin: admin} do
    assert {:ok, _} = Accounts.create_member(admin, %{name: "Bea", email: "bea@example.com"})

    assert {:error, {:invalid, %{email: "taken"}}} =
             Accounts.create_member(admin, %{name: "Other", email: " BEA@example.com"})

    assert {:error, {:invalid, %{email: "taken"}}} =
             Accounts.create_member(admin, %{name: "Ada again", email: "ada@example.com"})

    for attrs <- [
          %{name: "Bea", email: "invalid"},
          %{name: "Bea", email: "àbea@example.com"},
          %{name: "", email: "new@example.com"}
        ] do
      assert {:error, {:invalid, errors}} = Accounts.create_member(admin, attrs)
      assert map_size(errors) == 1
    end

    assert Repo.aggregate(UserSchema, :count) == 2
  end

  test "resetting replaces the password and revokes the member's sessions", %{admin: admin} do
    {member, old_password} = member!(admin)
    {:ok, token} = Accounts.start_session(member.email, old_password)
    {:ok, admin_token} = Accounts.start_session("ada@example.com", @password)

    assert {:ok, {%User{id: id}, new_password}} = Accounts.reset_member_password(admin, member.id)
    assert id == member.id
    refute new_password == old_password

    assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(token)
    assert {:error, :invalid_credentials} = Accounts.start_session(member.email, old_password)
    assert {:ok, _} = Accounts.start_session(member.email, new_password)
    assert {:ok, _} = Accounts.fetch_authenticated_user(admin_token)
  end

  test "deleting removes the member, their sessions and personal state", %{admin: admin} do
    {member, password} = member!(admin)
    {:ok, token} = Accounts.start_session(member.email, password)
    {:ok, member_actor} = Accounts.fetch_authenticated_user(token)

    movie =
      Repo.insert!(
        MovieSchema.changeset(%MovieSchema{}, %{provider: :tmdb, provider_id: 1, title: "Movie"})
      )

    assert :ok = Movies.mark_watched(member_actor, movie.id)
    assert :ok = Movies.mark_watched(admin, movie.id)

    assert :ok = Accounts.delete_member(admin, member.id)

    refute Repo.get(UserSchema, member.id)
    refute Repo.exists?(from s in SessionSchema, where: s.user_id == ^member.id)
    refute Repo.exists?(from w in MovieWatchedSchema, where: w.user_id == ^member.id)
    assert Repo.exists?(from w in MovieWatchedSchema, where: w.user_id == ^admin.id)
    assert {:error, :unauthenticated} = Accounts.fetch_authenticated_user(token)
    assert {:error, :not_found} = Accounts.delete_member(admin, member.id)
  end

  test "the administrator is never reset or deleted from member management", %{admin: admin} do
    assert {:error, :not_found} = Accounts.reset_member_password(admin, admin.id)
    assert {:error, :not_found} = Accounts.delete_member(admin, admin.id)
    assert {:error, :not_found} = Accounts.reset_member_password(admin, 99_999_999)
    assert {:ok, _} = Accounts.start_session("ada@example.com", @password)
  end

  test "users are listed admin first and only for the administrator", %{admin: admin} do
    {member, _} = member!(admin)
    assert {:ok, [%User{role: :admin}, listed]} = Accounts.list_users(admin)
    assert listed.id == member.id
  end

  test "members and anonymous callers are forbidden on every management use case", %{
    admin: admin
  } do
    {member, password} = member!(admin)
    {:ok, token} = Accounts.start_session(member.email, password)
    {:ok, member_actor} = Accounts.fetch_authenticated_user(token)

    for actor <- [member_actor, nil] do
      assert {:error, :forbidden} =
               Accounts.create_member(actor, %{name: "Eve", email: "eve@example.com"})

      assert {:error, :forbidden} = Accounts.list_users(actor)
      assert {:error, :forbidden} = Accounts.reset_member_password(actor, member.id)
      assert {:error, :forbidden} = Accounts.delete_member(actor, member.id)
    end

    assert Repo.aggregate(UserSchema, :count) == 2
    assert {:ok, _} = Accounts.start_session(member.email, password)
  end

  test "generated passwords never reach the log", %{admin: admin} do
    # The test config logs at :warning; Ecto and event logs are emitted at lower levels.
    Logger.put_process_level(self(), :debug)

    log =
      capture_log([level: :debug], fn ->
        {:ok, {member, password}} =
          Accounts.create_member(admin, %{name: "Bea", email: "bea@example.com"})

        {:ok, {_, reset}} = Accounts.reset_member_password(admin, member.id)
        send(self(), {:passwords, [password, reset]})
      end)

    assert_received {:passwords, passwords}

    for password <- passwords, do: refute(log =~ password)
  end

  defp member!(admin) do
    {:ok, {member, password}} =
      Accounts.create_member(admin, %{name: "Bea", email: "bea@example.com"})

    {member, password}
  end
end
