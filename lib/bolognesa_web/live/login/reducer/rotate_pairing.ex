defmodule BolognesaWeb.Login.Reducer.RotatePairing do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3]

  alias BolognesaWeb.DevicePairing
  alias Phoenix.HTML

  @rotation_ms :timer.minutes(3)

  @doc "Replace the pairing code so an older QR code no longer reaches this screen."
  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    unsubscribe(socket.assigns.pairing_code)
    code = DevicePairing.new_code()
    :ok = DevicePairing.subscribe(code)
    Process.send_after(self(), :rotate_pairing, @rotation_ms)

    qr_code =
      code
      |> DevicePairing.code_url()
      |> EQRCode.encode()
      |> EQRCode.svg(viewbox: true, class: "size-full")
      |> HTML.raw()

    socket
    |> assign(:pairing_code, code)
    |> assign(:pairing_qr_code, qr_code)
  end

  defp unsubscribe(nil), do: :ok
  defp unsubscribe(code), do: DevicePairing.unsubscribe(code)
end
