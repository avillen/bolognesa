defmodule BolognesaWeb.LiveSupport.CatalogTest do
  use ExUnit.Case, async: true
  alias BolognesaWeb.LiveSupport.Catalog

  test "a stale request's result is ignored and the current one is applied" do
    socket = %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, request_id: make_ref(), loading?: true, error: nil}
    }

    assert Catalog.apply_result(socket, :movies, make_ref(), {:exit, :boom}, "failed") == socket

    applied =
      Catalog.apply_result(socket, :movies, socket.assigns.request_id, {:exit, :boom}, "failed")

    assert %{loading?: false, error: "failed"} = applied.assigns
  end
end
