defmodule BolognesaWeb.Movie.Review.Components.CorrectionPanel do
  @moduledoc false
  use BolognesaWeb, :html

  attr :form, :any, required: true
  attr :selected_file_id, :any, required: true
  attr :selected_item, :any, required: true, doc: "the selected file's review item, once read"
  attr :searching?, :boolean, required: true
  attr :saving?, :boolean, required: true
  attr :candidates, :list, required: true

  def panel(assigns) do
    ~H"""
    <Card.card class="p-5 sm:p-7">
      <h2 class="text-lg font-semibold text-ink">{gettext("Corrección manual")}</h2>
      <p :if={is_nil(@selected_file_id)} class="mt-2 text-sm text-muted">
        {gettext("Selecciona un archivo de la lista.")}
      </p>
      <p
        :if={@selected_file_id && is_nil(@selected_item)}
        id="correction-file-loading"
        role="status"
        class="mt-2 text-sm text-muted"
      >
        {gettext("Cargando ficha…")}
      </p>
      <div :if={@selected_item} id="correction-file" class="mt-2 space-y-1 text-sm text-muted">
        <p>{gettext("Archivo seleccionado: %{value0}", value0: @selected_item.filename)}</p>
        <p :if={@selected_item.movie_title} id="correction-current-movie">
          {gettext("Actual:")} {@selected_item.movie_title}
        </p>
      </div>
      <.form
        for={@form}
        id="correction-form"
        phx-change="search"
        phx-submit="search"
        class="mt-5 space-y-4"
      >
        <.input
          field={@form[:query]}
          phx-debounce="300"
          id="correction-query"
          type="search"
          label={gettext("Buscar en TMDb")}
          class="w-full rounded-md border border-border-strong bg-raised px-4 py-3 text-ink outline-none focus:border-accent"
        />
        <Button.button
          id="correction-search"
          type="submit"
          disabled={is_nil(@selected_file_id) || @searching?}
          variant="outline"
          class="w-full"
        >{if @searching?, do: gettext("Buscando…"), else: gettext("Buscar")}</Button.button>
      </.form>
      <div id="correction-candidates" class="mt-5 space-y-2">
        <Button.button
          :for={candidate <- @candidates}
          id={"candidate-#{candidate.provider_id}"}
          type="button"
          phx-click="choose_candidate"
          phx-value-tmdb_id={candidate.provider_id}
          variant="outline"
          class="w-full justify-start whitespace-normal p-3 text-left font-normal"
        >{candidate.title} {candidate.year}</Button.button>
      </div>
      <.form for={@form} id="correction-choice-form" phx-submit="correct" class="mt-5 space-y-3">
        <.input
          field={@form[:tmdb_id]}
          id="correction-tmdb-id"
          type="number"
          label={gettext("ID de TMDb")}
          min="1"
          class="w-full rounded-md border border-border-strong bg-raised px-4 py-3 text-ink outline-none focus:border-accent"
        />
        <Button.button
          id="correction-submit"
          type="submit"
          disabled={is_nil(@selected_file_id) || @saving?}
          phx-disable-with={gettext("Guardando…")}
          class="w-full"
        >{gettext("Confirmar película")}</Button.button>
      </.form>
      <Button.button
        id="correction-unidentified"
        type="button"
        phx-click="unidentified"
        disabled={is_nil(@selected_file_id) || @saving?}
        variant="outline"
        class="mt-3 w-full"
      >{gettext("Dejar sin identificar")}</Button.button>
    </Card.card>
    """
  end
end
