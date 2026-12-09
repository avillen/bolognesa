defmodule BolognesaWeb.Home.Reducer.ApplyRecentTest do
  use ExUnit.Case, async: true
  alias BolognesaWeb.Home.Reducer.ApplyRecent
  alias BolognesaWeb.SocketFixtures

  setup do
    %{socket: SocketFixtures.socket(shelves: %{})}
  end

  test "each library keeps its own status", %{socket: socket} do
    socket =
      socket
      |> ApplyRecent.call(1, {:ok, {:ok, [:movie]}})
      |> ApplyRecent.call(2, {:ok, {:ok, []}})
      |> ApplyRecent.call(3, {:ok, {:error, :unavailable}})
      |> ApplyRecent.call(4, {:exit, :boom})

    assert %{
             1 => %{status: :ready, items: [:movie]},
             2 => %{status: :empty},
             3 => %{status: :error},
             4 => %{status: :error}
           } = socket.assigns.shelves
  end
end
