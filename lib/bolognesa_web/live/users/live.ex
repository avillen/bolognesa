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

  def handle_event("ask_reset", %{"id" => id}, socket),
    do: {:noreply, with_user_id(socket, id, &assign(&1, :confirm, {:reset, &2}))}

  def handle_event("ask_delete", %{"id" => id}, socket),
    do: {:noreply, with_user_id(socket, id, &assign(&1, :confirm, {:delete, &2}))}

  def handle_event("cancel_confirm", _params, socket),
    do: {:noreply, assign(socket, :confirm, nil)}

  def handle_event("reset_password", %{"id" => id}, socket) do
    socket = socket |> assign(:confirm, nil) |> with_user_id(id, &ResetPassword.call/2)
    {:noreply, socket}
  end

  def handle_event("delete", %{"id" => id}, socket) do
    socket =
      socket
      |> assign(:confirm, nil)
      |> with_user_id(id, &Delete.call/2)
      |> LoadUsers.call()

    {:noreply, socket}
  end

  def handle_event("dismiss_password", _params, socket),
    do: {:noreply, assign(socket, :generated, nil)}

  defp with_user_id(socket, id, operation) when is_binary(id) do
    case Integer.parse(id) do
      {user_id, ""} -> operation.(socket, user_id)
      _ -> socket
    end
  end

  defp with_user_id(socket, _id, _operation), do: socket

  attr :action, :atom, required: true, values: [:reset, :delete]
  attr :user_id, :integer, required: true
  attr :event, :string, required: true
  attr :label, :string, required: true
  slot :inner_block, required: true

  defp confirmation(assigns) do
    ~H"""
    <p class="w-full text-sm text-accent-soft">{render_slot(@inner_block)}</p>
    <Button.button
      id={"confirm-#{@action}-#{@user_id}"}
      type="button"
      phx-click={@event}
      phx-value-id={@user_id}
      phx-mounted={JS.focus()}
    >
      {@label}
    </Button.button>
    <Button.button
      id={"cancel-confirm-#{@user_id}"}
      type="button"
      variant="outline"
      phx-click="cancel_confirm"
    >
      {gettext("Cancelar")}
    </Button.button>
    """
  end
end
