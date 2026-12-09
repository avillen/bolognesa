defmodule BolognesaWeb.SocketFixtures do
  @moduledoc "Builds the minimal LiveView socket that reducer tests run against."

  alias Phoenix.Component
  alias Phoenix.LiveView.Socket

  @doc "A disconnected socket with flash support and the given assigns."
  @spec socket(map() | keyword()) :: Socket.t()
  def socket(assigns \\ %{}) do
    Component.assign(
      %Socket{
        assigns: %{__changed__: %{}, flash: %{}},
        private: %{live_temp: %{}}
      },
      assigns
    )
  end
end
