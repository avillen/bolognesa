defmodule Bolognesa.Accounts do
  @moduledoc "Public accounts and access facade."
  alias Bolognesa.Accounts.Application.UseCases.ChangePassword
  alias Bolognesa.Accounts.Application.UseCases.CreateMember
  alias Bolognesa.Accounts.Application.UseCases.DeleteMember
  alias Bolognesa.Accounts.Application.UseCases.EndSession
  alias Bolognesa.Accounts.Application.UseCases.FetchAuthenticatedAdmin
  alias Bolognesa.Accounts.Application.UseCases.InstallAdmin
  alias Bolognesa.Accounts.Application.UseCases.ListUsers
  alias Bolognesa.Accounts.Application.UseCases.ResetMemberPassword
  alias Bolognesa.Accounts.Application.UseCases.ResolveSession
  alias Bolognesa.Accounts.Application.UseCases.StartPairedSession
  alias Bolognesa.Accounts.Application.UseCases.StartSession
  alias Bolognesa.Accounts.Application.UseCases.UpdateLocale

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Accounts.Domain.Entities.Session
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.Policies.Authorization
  alias Bolognesa.Accounts.Domain.ValueObjects.Locale
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.NewAdmin
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.NewMember
  alias Bolognesa.Accounts.Infrastructure.Repositories.EctoUserRepository
  alias Bolognesa.Accounts.Infrastructure.Services.BcryptHasher

  @spec setup_status() :: {:ok, :open | :closed} | {:error, :unavailable}
  def setup_status do
    case EctoUserRepository.admin_exists?() do
      {:ok, true} -> {:ok, :closed}
      {:ok, false} -> {:ok, :open}
      {:error, :unavailable} = error -> error
    end
  end

  @spec install_admin(NewAdmin.attrs()) ::
          {:ok, AuthenticatedUser.t()}
          | {:error, {:invalid, NewAdmin.validation_errors()} | :setup_closed | :unavailable}
  def install_admin(attrs) do
    with {:ok, user} <- InstallAdmin.call(attrs, EctoUserRepository, BcryptHasher) do
      {:ok, AuthenticatedUser.from_user(user)}
    end
  end

  @spec authorize(AuthenticatedUser.t() | nil, :admin | :browse) :: :ok | {:error, :forbidden}
  def authorize(actor, permission), do: Authorization.authorize(actor, permission)

  @spec fetch_authenticated_admin() ::
          {:ok, AuthenticatedUser.t()} | :not_found | {:error, :unavailable}
  def fetch_authenticated_admin, do: FetchAuthenticatedAdmin.call(EctoUserRepository)

  @spec start_session(User.email(), User.password()) ::
          {:ok, Session.token()} | {:error, :invalid_credentials | :unavailable}
  def start_session(email, password),
    do: StartSession.call(email, password, EctoUserRepository, BcryptHasher)

  @doc "Start a session for an account whose approval the caller has already verified."
  @spec start_paired_session(User.id()) ::
          {:ok, Session.token()} | {:error, :not_found | :unavailable}
  def start_paired_session(user_id), do: StartPairedSession.call(user_id, EctoUserRepository)

  @spec fetch_authenticated_user(Session.token() | nil) ::
          {:ok, AuthenticatedUser.t()} | {:error, :unauthenticated | :unavailable}
  def fetch_authenticated_user(token), do: ResolveSession.call(token, EctoUserRepository)

  @spec update_locale(AuthenticatedUser.t() | nil, Locale.t()) ::
          {:ok, AuthenticatedUser.t()}
          | {:error, :forbidden | :invalid_locale | :not_found | :unavailable}
  def update_locale(actor, locale), do: UpdateLocale.call(actor, locale, EctoUserRepository)

  @spec end_session(Session.token() | nil) :: :ok | {:error, :unavailable}
  def end_session(token), do: EndSession.call(token, EctoUserRepository)

  @spec change_password(
          AuthenticatedUser.t() | nil,
          Session.token() | nil,
          User.password(),
          User.password()
        ) :: ChangePassword.result()
  def change_password(actor, session_token, current_password, new_password) do
    ChangePassword.call(
      actor,
      session_token,
      current_password,
      new_password,
      EctoUserRepository,
      BcryptHasher
    )
  end

  @spec create_member(AuthenticatedUser.t() | nil, NewMember.attrs()) ::
          {:ok, {User.t(), User.password()}}
          | {:error, :forbidden | {:invalid, NewMember.validation_errors()} | :unavailable}
  def create_member(actor, attrs),
    do: CreateMember.call(actor, attrs, EctoUserRepository, BcryptHasher)

  @spec list_users(AuthenticatedUser.t() | nil) ::
          {:ok, [User.t()]} | {:error, :forbidden | :unavailable}
  def list_users(actor), do: ListUsers.call(actor, EctoUserRepository)

  @spec reset_member_password(AuthenticatedUser.t() | nil, User.id()) ::
          {:ok, {User.t(), User.password()}} | {:error, :forbidden | :not_found | :unavailable}
  def reset_member_password(actor, user_id),
    do: ResetMemberPassword.call(actor, user_id, EctoUserRepository, BcryptHasher)

  @spec delete_member(AuthenticatedUser.t() | nil, User.id()) ::
          :ok | {:error, :forbidden | :not_found | :unavailable}
  def delete_member(actor, user_id), do: DeleteMember.call(actor, user_id, EctoUserRepository)
end
