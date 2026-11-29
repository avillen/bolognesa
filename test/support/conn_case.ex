defmodule BolognesaWeb.ConnCase do
  alias Bolognesa.DataCase, as: BolognesaDataCase
  alias Bolognesa.Infrastructure.Persistence.UserSchema
  alias Bolognesa.Repo

  alias Phoenix.ConnTest
  alias Plug.Test, as: PlugTest

  @moduledoc """
  This module defines the test case to be used by
  tests that require setting up a connection.

  Such tests rely on `ConnTest` and also
  import other functionality to make it easier
  to build common data structures and query the data layer.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use BolognesaWeb.ConnCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      # The default endpoint for testing
      @endpoint BolognesaWeb.Endpoint

      use BolognesaWeb, :verified_routes

      # Import conveniences for testing with connections
      import Plug.Conn
      import Phoenix.ConnTest
      import BolognesaWeb.ConnCase
    end
  end

  @doc "Signs in the account behind `token` after demoting it to member."
  @spec log_in_member(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def log_in_member(conn, token) do
    Repo.update_all(UserSchema, set: [role: "member"])
    PlugTest.init_test_session(conn, user_token: token)
  end

  setup tags do
    BolognesaDataCase.setup_sandbox(tags)
    {:ok, conn: ConnTest.build_conn()}
  end
end
