defmodule BolognesaWeb.Series.Review.Reducer.ChooseSeriesCoordinator do
  @moduledoc "Chooses a search result, resets the earlier selection and loads its season."
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 2]
  alias BolognesaWeb.Series.Review.Reducer.LoadSeason
  alias BolognesaWeb.Series.Review.Reducer.ResetSelection
  alias BolognesaWeb.Series.Review.Suggestion
  @spec call(Phoenix.LiveView.Socket.t(), pos_integer() | nil) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{saving?: true}} = socket, _), do: socket

  # Until the reload lands, the open file still holds what it had before the save.
  def call(%{assigns: %{loading?: true}} = socket, _), do: socket

  def call(socket, id) do
    case Enum.find(socket.assigns.candidates, &(&1.provider_id == id)) do
      nil ->
        assign(socket, feedback: gettext("Selecciona una serie de los resultados."))

      candidate ->
        suggestion = Suggestion.of(socket.assigns.selected_item)
        season = (suggestion && suggestion.season_number) || 1

        socket
        |> ResetSelection.call()
        |> assign(series_id: id, series_title: candidate.title)
        |> LoadSeason.call(season)
    end
  end
end
