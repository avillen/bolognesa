defmodule BolognesaWeb.Movie.Review.Reducer.ApplyCorrectionResultCoordinator do
  @moduledoc "Applies a correction result and, once saved, clears the selection and reloads."
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3]
  alias BolognesaWeb.LiveSupport.AsyncRequest
  alias BolognesaWeb.Movie.Review.Reducer.Load
  alias BolognesaWeb.Movie.Review.Reducer.SelectFile

  @spec call(Phoenix.LiveView.Socket.t(), reference(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, ref, result) do
    case AsyncRequest.complete(socket, :correction, ref) do
      {:ok, socket} -> socket |> assign(:saving?, false) |> apply_result(result)
      :stale -> socket
    end
  end

  defp apply_result(socket, {:ok, {:ok, _}}) do
    socket
    |> SelectFile.call(nil)
    |> assign(:feedback, gettext("Corrección guardada."))
    |> Load.call()
  end

  defp apply_result(socket, _),
    do: assign(socket, :feedback, gettext("No se pudo guardar la corrección."))
end
