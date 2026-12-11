defmodule BolognesaWeb.Login.Reducer.Initialize do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3, to_form: 1]
  import Phoenix.LiveView, only: [redirect: 2, put_flash: 3]

  alias Bolognesa.Accounts
  alias BolognesaWeb.Login.Forms.Login
  alias BolognesaWeb.UserAuth

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    socket =
      socket
      |> assign(:current_scope, nil)
      |> assign(:page_title, gettext("Entrar"))

    case Accounts.setup_status() do
      {:ok, :open} ->
        redirect(socket, to: "/setup")

      {:ok, :closed} ->
        assign(socket, :form, to_form(Login.changeset()))

      {:error, :unavailable} ->
        socket
        |> assign(:form, to_form(Login.changeset()))
        |> put_flash(:error, UserAuth.service_unavailable_message())
    end
  end
end
