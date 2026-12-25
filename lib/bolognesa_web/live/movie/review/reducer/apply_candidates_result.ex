defmodule BolognesaWeb.Movie.Review.Reducer.ApplyCandidatesResult do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3]
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t(), reference(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, ref, result) do
    case AsyncRequest.complete(socket, :candidates, ref) do
      {:ok, socket} -> socket |> assign(:searching?, false) |> apply_result(result)
      :stale -> socket
    end
  end

  defp apply_result(socket, {:ok, {:ok, []}}),
    do: assign(socket, :feedback, gettext("No se encontraron películas."))

  defp apply_result(socket, {:ok, {:ok, candidates}}), do: assign(socket, :candidates, candidates)

  defp apply_result(socket, {:ok, {:error, :not_configured}}) do
    socket
    |> assign(:feedback, gettext("TMDb sin configurar. Añade TMDB_READ_TOKEN al servidor."))
  end

  defp apply_result(socket, _),
    do: assign(socket, :feedback, gettext("No se pudo buscar en TMDb."))
end
