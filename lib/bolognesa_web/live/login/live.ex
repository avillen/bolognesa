defmodule BolognesaWeb.Login.Live do
  @moduledoc false
  use BolognesaWeb, :live_view
  alias BolognesaWeb.DevicePairing
  alias BolognesaWeb.Login.Reducer.Initialize
  alias BolognesaWeb.Login.Reducer.RotatePairing

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> Initialize.call()
      |> assign(:pairing_code, nil)
      |> assign(:pairing_qr_code, nil)
      |> assign(:pairing_token, nil)

    if connected?(socket), do: {:ok, RotatePairing.call(socket)}, else: {:ok, socket}
  end

  @impl true
  def handle_info(:rotate_pairing, socket), do: {:noreply, RotatePairing.call(socket)}

  def handle_info({:approved, user_id}, socket),
    do: {:noreply, assign(socket, :pairing_token, DevicePairing.sign(user_id))}
end
