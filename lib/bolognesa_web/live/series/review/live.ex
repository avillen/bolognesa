defmodule BolognesaWeb.Series.Review.Live do
  @moduledoc false
  use BolognesaWeb, :live_view
  on_mount {BolognesaWeb.UserAuth, :ensure_admin}
  alias Bolognesa.Series
  alias BolognesaWeb.MediaComponents
  alias BolognesaWeb.Params
  alias BolognesaWeb.ReviewComponents
  alias BolognesaWeb.Series.Review.Components.CorrectionPanel
  alias BolognesaWeb.Series.Review.Components.ReviewItem
  alias BolognesaWeb.Series.Review.Paths
  alias BolognesaWeb.Series.Review.Reducer.ApplyCandidatesResult
  alias BolognesaWeb.Series.Review.Reducer.ApplyCorrectionResultCoordinator
  alias BolognesaWeb.Series.Review.Reducer.ApplyReviewsResultCoordinator
  alias BolognesaWeb.Series.Review.Reducer.ApplySeasonResult
  alias BolognesaWeb.Series.Review.Reducer.BeginCorrectionCoordinator
  alias BolognesaWeb.Series.Review.Reducer.ChooseSeriesCoordinator
  alias BolognesaWeb.Series.Review.Reducer.CloseFileCoordinator
  alias BolognesaWeb.Series.Review.Reducer.Initialize
  alias BolognesaWeb.Series.Review.Reducer.Load
  alias BolognesaWeb.Series.Review.Reducer.LoadSeason
  alias BolognesaWeb.Series.Review.Reducer.ResetSelection
  alias BolognesaWeb.Series.Review.Reducer.Save
  alias BolognesaWeb.Series.Review.Reducer.Search
  @impl true
  def mount(_, _, socket), do: {:ok, Initialize.call(socket)}
  @impl true
  def handle_params(_, _, %{assigns: %{saving?: true}} = socket), do: {:noreply, socket}

  def handle_params(params, _, socket) do
    page = Params.page(params["page"])
    file_id = Params.positive_integer(params["file_id"])

    queue = if params["queue"] == "other", do: :other, else: :review

    socket =
      if file_id != socket.assigns.selected_file_id,
        do: CloseFileCoordinator.call(socket),
        else: socket

    {:noreply, socket |> assign(:queue, queue) |> Load.call(page, file_id)}
  end

  @impl true
  def handle_event("search", _params, %{assigns: %{saving?: true}} = socket),
    do: {:noreply, socket}

  def handle_event("search", %{"search" => %{"query" => query}}, socket),
    do: {:noreply, socket |> ResetSelection.call() |> Search.call(query)}

  def handle_event("choose", %{"id" => id}, socket),
    do: {:noreply, ChooseSeriesCoordinator.call(socket, Params.positive_integer(id))}

  # The field is briefly empty while the number is being retyped.
  def handle_event("season", %{"season" => %{"number" => ""}}, socket), do: {:noreply, socket}

  def handle_event("season", %{"season" => %{"number" => number}}, socket) do
    case Params.integer(number, 0..100_000_000) do
      nil ->
        {:noreply, assign(socket, :feedback, gettext("Temporada inválida."))}

      value when value == socket.assigns.season_number ->
        {:noreply, socket}

      value ->
        {:noreply, LoadSeason.call(socket, value)}
    end
  end

  def handle_event("correct", params, socket),
    do: {:noreply, BeginCorrectionCoordinator.call(socket, Map.get(params, "selection", %{}))}

  def handle_event("unidentified", _, socket),
    do: {:noreply, Save.call(socket, :unidentified)}

  def handle_event("retry", _, %{assigns: %{saving?: true}} = socket), do: {:noreply, socket}

  def handle_event("retry", %{"file_id" => id}, socket) do
    result =
      case Params.positive_integer(id) do
        nil -> {:error, :invalid_choice}
        file_id -> Series.retry(socket.assigns.current_scope.actor, file_id)
      end

    socket =
      case result do
        {:ok, _} ->
          socket
          |> clear_flash()
          |> put_flash(:info, gettext("Identificación solicitada de nuevo."))
          |> Load.call(socket.assigns.page, socket.assigns.selected_file_id)

        _ ->
          socket |> clear_flash() |> put_flash(:error, gettext("No se pudo reintentar."))
      end

    {:noreply, socket}
  end

  @impl true
  def handle_async({:reviews, ref}, result, socket),
    do: {:noreply, ApplyReviewsResultCoordinator.call(socket, ref, result)}

  def handle_async({:candidates, ref}, result, socket),
    do: {:noreply, ApplyCandidatesResult.call(socket, ref, result)}

  def handle_async({:season, ref}, result, socket),
    do: {:noreply, ApplySeasonResult.call(socket, ref, result)}

  def handle_async({:correction, ref}, result, socket),
    do: {:noreply, ApplyCorrectionResultCoordinator.call(socket, ref, result)}
end
