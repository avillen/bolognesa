defmodule BolognesaWeb.Users.Live do
  @moduledoc false
  use BolognesaWeb, :live_view
  on_mount {BolognesaWeb.UserAuth, :require_admin}
  alias BolognesaWeb.Users.Reducer.Create
  alias BolognesaWeb.Users.Reducer.Delete
  alias BolognesaWeb.Users.Reducer.Initialize
  alias BolognesaWeb.Users.Reducer.LoadUsers
  alias BolognesaWeb.Users.Reducer.ResetPassword

  @impl true
  def mount(_params, _session, socket),
    do: {:ok, socket |> Initialize.call() |> LoadUsers.call()}

  @impl true
  def handle_event("create", %{"member" => params}, socket),
    do: {:noreply, socket |> Create.call(params) |> LoadUsers.call()}

  def handle_event("reset_password", %{"id" => id}, socket),
    do: {:noreply, with_user_id(socket, id, &ResetPassword.call/2)}

  def handle_event("ask_delete", %{"id" => id}, socket),
    do: {:noreply, with_user_id(socket, id, &assign(&1, :delete_target, &2))}

  def handle_event("cancel_delete", _params, socket),
    do: {:noreply, assign(socket, :delete_target, nil)}

  def handle_event("delete", %{"id" => id}, socket),
    do: {:noreply, socket |> with_user_id(id, &Delete.call/2) |> LoadUsers.call()}

  def handle_event("dismiss_password", _params, socket),
    do: {:noreply, assign(socket, :generated, nil)}

  defp with_user_id(socket, id, operation) when is_binary(id) do
    case Integer.parse(id) do
      {user_id, ""} -> operation.(socket, user_id)
      _ -> socket
    end
  end

  defp with_user_id(socket, _id, _operation), do: socket
end
