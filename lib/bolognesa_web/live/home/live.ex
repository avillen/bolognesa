defmodule BolognesaWeb.Home.Live do
  @moduledoc false
  use BolognesaWeb, :live_view
  alias BolognesaWeb.Home.Components.Shelf
  alias BolognesaWeb.Home.Reducer.ApplyRecent
  alias BolognesaWeb.Home.Reducer.Initialize
  alias BolognesaWeb.Home.Reducer.RetryRecent

  @impl true
  def mount(_params, _session, socket), do: {:ok, Initialize.call(socket)}

  @impl true
  def handle_event("retry-recent", %{"library-id" => id}, socket),
    do: {:noreply, RetryRecent.call(socket, id)}

  @impl true
  def handle_async({:recent, library_id}, result, socket),
    do: {:noreply, ApplyRecent.call(socket, library_id, result)}
end
