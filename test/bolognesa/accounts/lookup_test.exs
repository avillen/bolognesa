defmodule Bolognesa.Accounts.LookupTest do
  use Bolognesa.DataCase, async: false

  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Infrastructure.Repositories.EctoUserRepository, as: Repository

  test "missing account resources return not_found" do
    assert :not_found = Repository.fetch_user_by_email("missing@example.com")
    assert :not_found = Repository.fetch_active_session("missing", DateTime.utc_now())
  end

  test "account lookups return the resource inside an ok tuple" do
    assert {:ok, actor} =
             Accounts.install_admin(%{
               name: "Ada",
               email: "ada@example.com",
               password: "correct horse battery staple"
             })

    assert {:ok, {user, hash}} = Repository.fetch_user_by_email(actor.email)
    assert user.id == actor.id
    assert Bcrypt.verify_pass("correct horse battery staple", hash)
  end
end
