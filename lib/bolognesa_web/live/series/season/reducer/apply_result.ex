defmodule BolognesaWeb.Series.Season.Reducer.ApplyResult do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [stream: 4]
  alias Bolognesa.Series.Application.UseCases.ListEpisodes.Response, as: EpisodePage
  alias BolognesaWeb.Series.SeasonLabel

  @type result ::
          {:ok,
           {:ok, EpisodePage.t()}
           | {:error, :forbidden | :not_found | :invalid_page | :unavailable}}
          | {:exit, term()}
  @spec call(Phoenix.LiveView.Socket.t(), reference(), result()) :: Phoenix.LiveView.Socket.t()
  def call(socket, request, result) do
    if socket.assigns.request_id == request, do: apply_result(socket, result), else: socket
  end

  defp apply_result(socket, {:ok, {:ok, detail}}),
    do:
      socket
      |> assign(
        detail: detail,
        page_title: "#{detail.series.title}: #{SeasonLabel.label(detail.season.number)}",
        loading?: false,
        total: detail.total,
        page_size: detail.page_size
      )
      |> stream(:episodes, detail.items, reset: true)

  defp apply_result(socket, _),
    do:
      assign(socket,
        loading?: false,
        error: gettext("No se pudo cargar esta ficha. Vuelve a intentarlo.")
      )
end
