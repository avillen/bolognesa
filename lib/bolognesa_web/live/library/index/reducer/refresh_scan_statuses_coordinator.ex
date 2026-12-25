defmodule BolognesaWeb.Library.Index.Reducer.RefreshScanStatusesCoordinator do
  @moduledoc """
  Reads a pending status change, starting at most one such read per interval.

  A change that cannot be read yet stays pending until the running read returns or the
  interval elapses, so the last one is always followed by a read.
  """
  import Phoenix.Component, only: [assign: 3]

  alias BolognesaWeb.Library.Index.Reducer.FetchScanStatuses

  @interval_ms 2_000

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(
        %{assigns: %{scan_refresh_pending?: true, scan_loading?: false, scan_throttle_timer: nil}} =
          socket
      ) do
    timer = Process.send_after(self(), :scan_refresh_interval_elapsed, @interval_ms)

    socket
    |> assign(:scan_throttle_timer, timer)
    |> FetchScanStatuses.call()
  end

  def call(socket), do: socket
end
