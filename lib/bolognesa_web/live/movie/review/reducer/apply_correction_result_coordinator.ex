defmodule BolognesaWeb.Movie.Review.Reducer.ApplyCorrectionResultCoordinator do
  @moduledoc """
  Applies a correction result and, once saved, reloads the review list. A file from the
  review queue stays locked until the next one is chosen.
  """
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [put_flash: 3, clear_flash: 1]
  alias BolognesaWeb.LiveSupport.AsyncRequest
  alias BolognesaWeb.Movie.Review.Reducer.Load
  alias BolognesaWeb.Movie.Review.Reducer.LoadSelected

  @spec call(Phoenix.LiveView.Socket.t(), reference(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, ref, result) do
    case AsyncRequest.complete(socket, :correction, ref) do
      {:ok, socket} -> apply_result(socket, result)
      :stale -> socket
    end
  end

  defp apply_result(%{assigns: %{selected_item: %{reviewable?: true}}} = socket, {:ok, {:ok, _}}) do
    socket
    |> assign(:advance_from, socket.assigns.selected_file_id)
    |> assign(:queue, :review)
    |> Load.call()
  end

  defp apply_result(socket, {:ok, {:ok, _}}) do
    socket
    |> assign(:saving?, false)
    |> clear_flash()
    |> put_flash(:info, gettext("Identificación guardada."))
    |> Load.call()
    |> LoadSelected.call()
  end

  defp apply_result(socket, {:ok, {:error, :source_changed}}),
    do: failed(socket, gettext("El archivo ha cambiado. Recarga antes de corregirlo."))

  defp apply_result(socket, _),
    do: failed(socket, gettext("No se pudo guardar la corrección."))

  defp failed(socket, feedback),
    do: socket |> assign(:saving?, false) |> assign(:feedback, feedback)
end
