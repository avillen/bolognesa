defmodule BolognesaWeb.Series.Review.Components.CorrectionPanel do
  @moduledoc false
  use BolognesaWeb, :html

  attr :selected_item, :any, required: true
  attr :search_form, :any, required: true
  attr :season_form, :any, required: true
  attr :selection_form, :any, required: true
  attr :candidates, :any, required: true
  attr :episodes, :any, required: true
  attr :series_id, :any, required: true
  attr :series_title, :any, required: true
  attr :season_number, :any, required: true
  attr :episode_numbers, :list, required: true
  attr :searching?, :boolean, required: true
  attr :season_loading?, :boolean, required: true
  attr :saving?, :boolean, required: true

  @spec panel(map()) :: Phoenix.LiveView.Rendered.t()
  def panel(assigns) do
    ~H"""
    <Card.card id="series-file-correction" class="space-y-4 p-5">
      <h2 class="text-lg font-semibold break-all">
        {gettext("Corregir")} {@selected_item.filename}
      </h2>
      <p :if={@selected_item.episode_numbers != []}>
        {gettext("Actual:")} {@selected_item.series_title} {gettext("· temporada")} {@selected_item.season_number} {gettext(
          "· episodios"
        )} {Enum.join(
          @selected_item.episode_numbers,
          ", "
        )}
      </p>
      <p>
        {gettext(
          "La selección sustituye todos los episodios asociados a este archivo. Especiales: temporada 0."
        )}
      </p>
      <.form
        for={@search_form}
        id="series-search"
        phx-change="search"
        phx-submit="search"
        class="flex flex-wrap gap-2 items-end"
      >
        <.input
          field={@search_form[:query]}
          phx-debounce="300"
          label={gettext("Buscar serie en TMDb")}
          disabled={@saving?}
        />
        <Button.button disabled={@saving? || @searching?}>{gettext("Buscar")}</Button.button>
      </.form>
      <p :if={@searching?} role="status">{gettext("Buscando series…")}</p>
      <div id="series-candidates" phx-update="stream" class="flex flex-wrap gap-2">
        <Button.button
          :for={{dom_id, candidate} <- @candidates}
          id={dom_id}
          phx-click="choose"
          phx-value-id={candidate.provider_id}
          disabled={@saving?}
          variant="outline"
        >{candidate.title} {candidate.year}</Button.button>
      </div>
      <div :if={@series_id} class="space-y-4">
        <p>{gettext("Serie seleccionada:")} {@series_title}</p>
        <.form
          for={@season_form}
          id="series-season-form"
          phx-submit="season"
          class="flex flex-wrap gap-2 items-end"
        >
          <.input
            type="number"
            field={@season_form[:number]}
            label={gettext("Temporada")}
            min="0"
            disabled={@saving?}
          />
          <Button.button disabled={@saving? || @season_loading?} variant="outline">
            {gettext("Cargar episodios")}
          </Button.button>
        </.form>
        <p :if={@season_loading?} role="status">{gettext("Cargando temporada…")}</p>
        <.form
          for={@selection_form}
          id="series-correction-form"
          phx-submit="correct"
          class="space-y-3"
        >
          <input type="hidden" name="selection[episode_numbers][]" value="" />
          <div id="series-episode-selection" phx-update="stream" class="space-y-2">
            <label
              :for={{dom_id, episode} <- @episodes}
              id={dom_id}
              class="flex gap-3 items-center"
            >
              <input
                type="checkbox"
                name="selection[episode_numbers][]"
                value={episode.number}
                disabled={@saving?}
                class="size-5 shrink-0 accent-accent focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-accent"
              />
              <span>{episode.number}. {episode.title}</span>
            </label>
          </div>
          <Button.button disabled={@saving? || @season_number == nil || @episode_numbers == []}>
            {if @saving?, do: gettext("Guardando…"), else: gettext("Guardar selección completa")}
          </Button.button>
        </.form>
      </div>
      <Button.button phx-click="unidentified" disabled={@saving?} variant="outline">
        {gettext("Marcar sin identificar")}
      </Button.button>
    </Card.card>
    """
  end
end
