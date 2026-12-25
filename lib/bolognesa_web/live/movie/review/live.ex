defmodule BolognesaWeb.Movie.Review.Live do
  @moduledoc false
  use BolognesaWeb, :live_view
  on_mount {BolognesaWeb.UserAuth, :ensure_admin}
  alias Bolognesa.Movies
  alias BolognesaWeb.MediaComponents
  alias BolognesaWeb.Movie.Review.Components.CorrectionPanel
  alias BolognesaWeb.Movie.Review.Components.ReviewItem
  alias BolognesaWeb.Movie.Review.Paths
  alias BolognesaWeb.Movie.Review.Reducer.ApplyCandidatesResult
  alias BolognesaWeb.Movie.Review.Reducer.ApplyCorrectionResultCoordinator
  alias BolognesaWeb.Movie.Review.Reducer.ApplyReviewsResultCoordinator
  alias BolognesaWeb.Movie.Review.Reducer.ApplySelectedResultCoordinator
  alias BolognesaWeb.Movie.Review.Reducer.BeginCorrection
  alias BolognesaWeb.Movie.Review.Reducer.Initialize
  alias BolognesaWeb.Movie.Review.Reducer.Load
  alias BolognesaWeb.Movie.Review.Reducer.LoadSelected
  alias BolognesaWeb.Movie.Review.Reducer.Search
  alias BolognesaWeb.Movie.Review.Reducer.SelectFile
  alias BolognesaWeb.Params
  alias BolognesaWeb.ReviewComponents

  @impl true
  def mount(_params, _session, socket) do
    {:ok, Initialize.call(socket)}
  end

  # A patch during a save would cancel the correction before its result is shown.
  @impl true
  def handle_params(_params, _uri, %{assigns: %{saving?: true}} = socket), do: {:noreply, socket}

  def handle_params(params, _uri, socket) do
    page = Params.page(params["page"])
    queue = if params["queue"] == "other", do: :other, else: :review
    file_id = Params.positive_integer(params["file_id"])

    socket =
      if file_id != socket.assigns.selected_file_id,
        do: socket |> SelectFile.call(file_id) |> LoadSelected.call(),
        else: socket

    {:noreply, socket |> assign(page: page, queue: queue) |> Load.call()}
  end

  @impl true
  def handle_event(_event, _params, %{assigns: %{saving?: true}} = socket),
    do: {:noreply, socket}

  def handle_event("search", %{"correction" => %{"query" => query}}, socket),
    do: {:noreply, Search.call(socket, query)}

  def handle_event("choose_candidate", %{"id" => id}, socket) do
    id = Params.positive_integer(id)

    case Enum.find(socket.assigns.candidates, &(&1.provider_id == id)) do
      nil -> {:noreply, assign(socket, :feedback, gettext("Candidato inválido."))}
      candidate -> {:noreply, choose(socket, {:poster, candidate}, "")}
    end
  end

  def handle_event("choose_id", %{"correction" => %{"tmdb_id" => value}}, socket),
    do: {:noreply, choose_id(socket, value)}

  # Pressing Enter in the ID field is the latest action, so that ID is what gets saved.
  def handle_event("correct", %{"correction" => %{"tmdb_id" => value}}, socket),
    do: {:noreply, socket |> choose_id(value) |> correct()}

  def handle_event("correct", _params, socket), do: {:noreply, correct(socket)}

  def handle_event("unidentified", _params, socket) do
    case socket.assigns.selected_item do
      nil ->
        {:noreply, assign(socket, :feedback, gettext("Selecciona un archivo."))}

      item ->
        {:noreply, BeginCorrection.call(socket, item.file_id, :unidentified)}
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
         |> clear_flash()
         |> put_flash(:info, gettext("Identificación solicitada de nuevo."))
         |> Load.call()
         |> LoadSelected.call()}

      _ ->
        {:noreply,
         socket |> clear_flash() |> put_flash(:error, gettext("No se pudo reintentar."))}
    end
  end

  @impl true
  def handle_async({:reviews, ref}, result, socket),
    do: {:noreply, ApplyReviewsResultCoordinator.call(socket, ref, result)}

  def handle_async({:selected, ref}, result, socket),
    do: {:noreply, ApplySelectedResultCoordinator.call(socket, ref, result)}

  def handle_async({:candidates, ref}, result, socket),
    do: {:noreply, ApplyCandidatesResult.call(socket, ref, result)}

  def handle_async({:correction, ref}, result, socket),
    do: {:noreply, ApplyCorrectionResultCoordinator.call(socket, ref, result)}

  defp choose_id(socket, value) do
    choice =
      case Params.positive_integer(value) do
        nil -> nil
        id -> {:id, id}
      end

    choose(socket, choice, value)
  end

  defp choose(socket, choice, tmdb_id) do
    query = socket.assigns.form[:query].value || ""

    assign(socket,
      choice: choice,
      feedback: nil,
      form: to_form(%{"query" => query, "tmdb_id" => tmdb_id}, as: :correction)
    )
  end

  defp correct(%{assigns: %{selected_item: item, choice: choice}} = socket)
       when is_nil(item) or is_nil(choice),
       do: assign(socket, :feedback, gettext("Selecciona una película válida."))

  defp correct(%{assigns: %{selected_item: item, choice: choice}} = socket),
    do: BeginCorrection.call(socket, item.file_id, {:tmdb, choice_id(choice)})

  defp choice_id({:id, id}), do: id
  defp choice_id({:poster, candidate}), do: candidate.provider_id
end
