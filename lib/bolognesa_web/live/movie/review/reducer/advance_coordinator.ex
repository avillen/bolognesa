defmodule BolognesaWeb.Movie.Review.Reducer.AdvanceCoordinator do
  @moduledoc "After saving a queued file, opens the next one from the reloaded page."
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 2, assign: 3]
  import Phoenix.LiveView, only: [push_patch: 2, put_flash: 3, clear_flash: 1]
  alias BolognesaWeb.Movie.Review.Paths
  alias BolognesaWeb.Movie.Review.Reducer.Load

  @spec call(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, {:ok, {:ok, rows}}) do
    %{advance_from: saved, page: page} = socket.assigns
    next = Enum.find(rows.items, &(&1.file_id > saved)) || List.first(rows.items)

    cond do
      next -> open(socket, Paths.review(:review, page, next.file_id))
      rows.total > 0 and page > 1 -> socket |> assign(:page, 1) |> Load.call()
      true -> open(socket, Paths.review(:review, 1))
    end
  end

  def call(socket, _result) do
    socket
    |> finish()
    |> assign(loading?: false, error: gettext("No se pudo cargar la revisión."))
  end

  # The flash is set together with the patch so it survives it.
  defp open(socket, path), do: socket |> finish() |> push_patch(to: path)

  defp finish(socket) do
    socket
    |> assign(saving?: false, advance_from: nil)
    |> clear_flash()
    |> put_flash(:info, gettext("Identificación guardada."))
  end
end
