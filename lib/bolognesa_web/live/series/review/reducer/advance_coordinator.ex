defmodule BolognesaWeb.Series.Review.Reducer.AdvanceCoordinator do
  @moduledoc "After saving a queued file, opens the next one from the reloaded page."
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [push_patch: 2, put_flash: 3, clear_flash: 1]
  alias BolognesaWeb.Series.Review.Paths
  alias BolognesaWeb.Series.Review.Reducer.ApplyReviewsResult
  alias BolognesaWeb.Series.Review.Reducer.Load

  @spec call(Phoenix.LiveView.Socket.t(), {:ok, term()} | {:exit, term()}) ::
          Phoenix.LiveView.Socket.t()
  def call(socket, {:ok, {:ok, {rows, _item}}}) do
    %{advance_from: saved, page: page} = socket.assigns
    next = Enum.find(rows.items, &(&1.file_id > saved)) || List.first(rows.items)

    cond do
      next -> open(socket, Paths.review(:review, page, next.file_id))
      rows.total > 0 and page > 1 -> Load.call(socket, 1, socket.assigns.selected_file_id)
      true -> open(socket, Paths.review(:review, 1))
    end
  end

  def call(socket, result), do: socket |> finish() |> ApplyReviewsResult.call(result)

  # The flash is set together with the patch so it survives it.
  defp open(socket, path), do: socket |> finish() |> push_patch(to: path)

  defp finish(socket) do
    socket
    |> assign(saving?: false, advance_from: nil)
    |> clear_flash()
    |> put_flash(:info, gettext("Identificación guardada."))
  end
end
