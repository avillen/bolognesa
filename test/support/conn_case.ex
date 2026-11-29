defmodule BolognesaWeb.ConnCase do
  alias Bolognesa.Accounts
  alias Bolognesa.DataCase, as: BolognesaDataCase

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

  @doc "Signs in a new member account, created by the administrator behind `admin_token`."
  @spec log_in_member(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def log_in_member(conn, admin_token) do
    {:ok, admin} = Accounts.fetch_authenticated_user(admin_token)
    email = "member-#{System.unique_integer([:positive])}@example.com"
    {:ok, {_user, password}} = Accounts.create_member(admin, %{name: "Grace", email: email})
    {:ok, token} = Accounts.start_session(email, password)
    PlugTest.init_test_session(conn, user_token: token)
  end

  setup tags do
    BolognesaDataCase.setup_sandbox(tags)
    {:ok, conn: ConnTest.build_conn()}
  end
end
