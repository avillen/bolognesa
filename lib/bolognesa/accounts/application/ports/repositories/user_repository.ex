defmodule Bolognesa.Accounts.Application.Ports.Repositories.UserRepository do
  @moduledoc "Storage operations needed by account use cases."
  alias Bolognesa.Accounts.Application.Ports.Services.PasswordHasher
  alias Bolognesa.Accounts.Domain.Entities.Session
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.ValueObjects.Locale
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.NewAdmin
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.NewMember

  @typedoc "Module implementing the repository behaviour."
  @type adapter :: atom()

  @typedoc "Account and password hash used to verify credentials."
  @type user_credentials :: {User.t(), PasswordHasher.hash()}

  @callback update_locale(User.id(), Locale.t()) ::
              {:ok, User.t()} | {:error, :not_found | :unavailable}
  @callback admin_exists?() :: {:ok, boolean()} | {:error, :unavailable}
  @callback insert_initial_admin(NewAdmin.t(), PasswordHasher.hash()) ::
              {:ok, User.t()} | {:error, :setup_closed | :unavailable}
  @callback fetch_user_by_email(User.email()) ::
              {:ok, user_credentials()} | :not_found | {:error, :unavailable}
  @callback fetch_admin() :: {:ok, User.t()} | :not_found | {:error, :unavailable}
  @doc "Returns `{:error, :not_found}` when the account no longer exists."
  @callback insert_session(Session.t()) ::
              :ok | {:error, :not_found | :unavailable}
  @callback fetch_active_session(Session.token_hash(), checked_at :: DateTime.t()) ::
              {:ok, User.t()} | :not_found | {:error, :unavailable}
  @callback insert_member(NewMember.t(), PasswordHasher.hash()) ::
              {:ok, User.t()} | {:error, :email_taken | :unavailable}
  @doc "Every account, admin first, then by name and ID; bounded by the household's account count."
  @callback list_users() :: {:ok, [User.t()]} | {:error, :unavailable}
  @doc "Atomically replace a member's password hash and revoke all of that member's sessions."
  @callback replace_member_password(User.id(), PasswordHasher.hash()) ::
              {:ok, User.t()} | {:error, :not_found | :unavailable}
  @doc """
  Atomically replace an account's password hash while it still equals the verified one,
  and revoke every session of the account except the kept one.
  """
  @callback replace_own_password(
              User.id(),
              verified :: PasswordHasher.hash(),
              replacement :: PasswordHasher.hash(),
              kept :: Session.token_hash()
            ) :: {:ok, User.t()} | {:error, :not_found | :unavailable}
  @doc "Delete a member; sessions and personal state cascade in the database."
  @callback delete_member(User.id()) ::
              {:ok, User.t()} | {:error, :not_found | :unavailable}
  @callback delete_session(Session.token_hash()) ::
              {:ok, :deleted | :not_found} | {:error, :unavailable}
end
