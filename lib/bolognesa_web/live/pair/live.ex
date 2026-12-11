defmodule BolognesaWeb.Pair.Live do
  @moduledoc false
  use BolognesaWeb, :live_view
  alias BolognesaWeb.DevicePairing

  @impl true
  def mount(%{"code" => code}, _session, socket) do
    if DevicePairing.valid_code?(code),
      do:
        {:ok,
         socket
         |> assign(:page_title, gettext("¿Entrar en otro dispositivo?"))
         |> assign(:code, code)
         |> assign(:approved?, false)},
      else: {:ok, redirect(socket, to: ~p"/")}
  end

  # Only this explicit confirmation signs the other device in; opening the URL does not.
  @impl true
  def handle_event("approve", _params, socket) do
    DevicePairing.approve(socket.assigns.code, socket.assigns.current_scope.actor.id)
    {:noreply, assign(socket, :approved?, true)}
  end
end
