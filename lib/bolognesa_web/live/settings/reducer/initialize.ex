defmodule BolognesaWeb.Settings.Reducer.Initialize do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3, to_form: 2]
  use Gettext, backend: BolognesaWeb.Gettext
  alias BolognesaWeb.Settings.Forms.Password
  alias BolognesaWeb.Settings.Forms.Preferences
  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    actor = socket.assigns.current_scope.actor

    socket
    |> assign(:page_title, gettext("Perfil"))
    |> assign(:account_name, actor.name)
    |> assign(:account_email, actor.email)
    |> assign(:logout_form, to_form(%{}, as: :logout))
    |> assign(:password_form, Password.build())
    |> assign(
      :form,
      to_form(Preferences.changeset(socket.assigns.current_scope.actor.locale), as: :preferences)
    )
  end
end
