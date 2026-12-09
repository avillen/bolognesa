defmodule BolognesaWeb.LiveSupport.AsyncRequestTest do
  use ExUnit.Case, async: true

  alias BolognesaWeb.LiveSupport.AsyncRequest
  alias Phoenix.Component
  alias Phoenix.LiveView.Socket

  setup do
    %{socket: Component.assign(%Socket{assigns: %{__changed__: %{}}}, requests: %{})}
  end

  test "only the latest request of a kind completes", %{socket: socket} do
    old = make_ref()
    current = make_ref()
    socket = Component.assign(socket, requests: %{search: current, load: old})

    assert AsyncRequest.complete(socket, :search, old) == :stale
    assert {:ok, completed} = AsyncRequest.complete(socket, :search, current)
    assert completed.assigns.requests == %{load: old}
    assert AsyncRequest.complete(completed, :search, current) == :stale
  end

  test "a cancelled request is stale when its exit arrives", %{socket: socket} do
    ref = make_ref()
    socket = Component.assign(socket, requests: %{search: ref, load: ref})

    cancelled = AsyncRequest.cancel(socket, :search)

    assert cancelled.assigns.requests == %{load: ref}
    assert AsyncRequest.complete(cancelled, :search, ref) == :stale
    assert AsyncRequest.cancel(cancelled, :search) == cancelled
  end
end
