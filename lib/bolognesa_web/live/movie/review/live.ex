defmodule BolognesaWeb.Movie.Review.Live do
  @moduledoc false
  use BolognesaWeb, :live_view
  on_mount {BolognesaWeb.UserAuth, :ensure_admin}
  alias Bolognesa.Movies
  alias BolognesaWeb.MediaComponents
  alias BolognesaWeb.Movie.Review.Components.CorrectionPanel
  alias BolognesaWeb.Movie.Review.Components.ReviewItem
  alias BolognesaWeb.Movie.Review.Reducer.ApplyCandidatesResult
  alias BolognesaWeb.Movie.Review.Reducer.ApplyCorrectionResultCoordinator
  alias BolognesaWeb.Movie.Review.Reducer.ApplyReviewsResult
  alias BolognesaWeb.Movie.Review.Reducer.ApplySelectedResult
  alias BolognesaWeb.Movie.Review.Reducer.BeginCorrection
  alias BolognesaWeb.Movie.Review.Reducer.Initialize
  alias BolognesaWeb.Movie.Review.Reducer.Load
  alias BolognesaWeb.Movie.Review.Reducer.LoadSelected
  alias BolognesaWeb.Movie.Review.Reducer.Search
  alias BolognesaWeb.Movie.Review.Reducer.SelectFile
  alias BolognesaWeb.Params

  @impl true
  def mount(_params, _session, socket) do
    {:ok, Initialize.call(socket)}
  end

  # A patch during a save would cancel the correction before its result is shown.
  @impl true
  def handle_params(_params, _uri, %{assigns: %{saving?: true}} = socket), do: {:noreply, socket}

  def handle_params(params, _uri, socket) do
    page = Params.page(params["page"])

    selected_file_id =
      Params.positive_integer(params["file_id"]) || socket.assigns.selected_file_id

    socket =
      if selected_file_id != socket.assigns.selected_file_id,
        do: socket |> SelectFile.call(selected_file_id) |> LoadSelected.call(),
        else: socket

    {:noreply, socket |> assign(:page, page) |> Load.call()}
  end

  @impl true
  def handle_event(event, _params, %{assigns: %{saving?: true}} = socket)
      when event in ["select", "retry"],
      do: {:noreply, socket}

  def handle_event("select", %{"file_id" => id}, socket) do
    case Params.fetch_positive(id) do
      {:ok, file_id} ->
        {:noreply, socket |> SelectFile.call(file_id) |> LoadSelected.call()}

      {:error, _} ->
        {:noreply, assign(socket, :feedback, gettext("Archivo inválido."))}
    end
  end

  def handle_event("search", %{"correction" => %{"query" => query}}, socket),
    do: {:noreply, Search.call(socket, query)}

  def handle_event("choose_candidate", %{"tmdb_id" => id}, socket) do
    case Params.fetch_positive(id) do
      {:ok, _} ->
        query = socket.assigns.form[:query].value || ""

        {:noreply,
         assign(socket, :form, to_form(%{"query" => query, "tmdb_id" => id}, as: :correction))}

      {:error, _} ->
        {:noreply, assign(socket, :feedback, gettext("Candidato inválido."))}
    end
  end

  def handle_event("correct", %{"correction" => %{"tmdb_id" => id}}, socket) do
    case {socket.assigns.selected_file_id, Params.fetch_positive(id)} do
      {file_id, {:ok, tmdb_id}} when is_integer(file_id) ->
        {:noreply, BeginCorrection.call(socket, file_id, {:tmdb, tmdb_id})}

      _ ->
        {:noreply, assign(socket, :feedback, gettext("Selecciona una película válida."))}
    end
  end

  def handle_event("unidentified", _params, socket) do
    case socket.assigns.selected_file_id do
      nil ->
        {:noreply, assign(socket, :feedback, gettext("Selecciona un archivo."))}

      file_id ->
        {:noreply, BeginCorrection.call(socket, file_id, :unidentified)}
    end
  end

  def handle_event("retry", %{"file_id" => id}, socket) do
    result =
      with {:ok, file_id} <- Params.fetch_positive(id),
           do: Movies.retry(socket.assigns.current_scope.actor, file_id)

    case result do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:feedback, gettext("Identificación solicitada de nuevo."))
         |> Load.call()}

      _ ->
        {:noreply, assign(socket, :feedback, gettext("No se pudo reintentar."))}
    end
  end

  @impl true
  def handle_async({:reviews, ref}, result, socket),
    do: {:noreply, ApplyReviewsResult.call(socket, ref, result)}

  def handle_async({:selected, ref}, result, socket),
    do: {:noreply, ApplySelectedResult.call(socket, ref, result)}

  def handle_async({:candidates, ref}, result, socket),
    do: {:noreply, ApplyCandidatesResult.call(socket, ref, result)}

  def handle_async({:correction, ref}, result, socket),
    do: {:noreply, ApplyCorrectionResultCoordinator.call(socket, ref, result)}
end
