defmodule BolognesaWeb.Settings.Live do
  @moduledoc false
  use BolognesaWeb, :live_view
  alias BolognesaWeb.Settings.Reducer.ChangePassword
  alias BolognesaWeb.Settings.Reducer.Initialize
  alias BolognesaWeb.Settings.Reducer.Save
  @impl true
  def mount(_params, session, socket),
    do: {:ok, socket |> put_private(:session_token, session["user_token"]) |> Initialize.call()}

  @impl true
  def handle_event("save", %{"preferences" => params}, socket),
    do: {:noreply, Save.call(socket, params)}

  def handle_event("change_password", %{"password" => params}, socket),
    do: {:noreply, ChangePassword.call(socket, params)}
end
