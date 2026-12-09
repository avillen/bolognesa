defmodule BolognesaWeb.Home.Reducer.RetryRecent do
  @moduledoc "Reads one library shelf again; ids outside the user's libraries are ignored."
  alias BolognesaWeb.Home.Reducer.LoadRecent
  alias BolognesaWeb.Params

  @spec call(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, value) do
    id = Params.positive_integer(value)

    case Enum.find(socket.assigns.navigation.libraries, &(&1.id == id)) do
      nil -> socket
      library -> LoadRecent.call(socket, library)
    end
  end
end
