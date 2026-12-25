defmodule BolognesaWeb.Series.Review.Reducer.ApplyCandidatesResult do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 2]
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t(), reference(), {:ok, term()} | {:exit, term()}) ::
          Phoenix.LiveView.Socket.t()
  def call(socket, ref, result) do
    case AsyncRequest.complete(socket, :candidates, ref) do
      {:ok, socket} -> apply_result(socket, result)
      :stale -> socket
    end
  end

  defp apply_result(socket, {:ok, {:ok, items}}) do
    assign(socket,
      searching?: false,
      candidates: items,
      feedback: if(items == [], do: gettext("No se encontraron series."), else: nil)
    )
  end

  defp apply_result(socket, _),
    do:
      assign(socket,
        searching?: false,
        feedback: gettext("No se pudo buscar en TMDb. Vuelve a intentarlo.")
      )
end
