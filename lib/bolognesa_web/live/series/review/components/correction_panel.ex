defmodule BolognesaWeb.Series.Review.Components.CorrectionPanel do
  @moduledoc false
  use BolognesaWeb, :html
  alias BolognesaWeb.ReviewComponents

  attr :selected_item, :any, required: true
  attr :search_form, :any, required: true
  attr :season_form, :any, required: true
  attr :selection_form, :any, required: true
  attr :candidates, :list, required: true
  attr :episodes, :any, required: true
  attr :series_id, :any, required: true
  attr :series_title, :any, required: true
  attr :season_number, :any, required: true
  attr :episode_numbers, :list, required: true
  attr :missing_episodes, :list, required: true
  attr :searching?, :boolean, required: true
  attr :season_loading?, :boolean, required: true
  attr :saving?, :boolean, required: true
  attr :feedback, :string, default: nil
  attr :class, :string, default: nil

  @spec panel(map()) :: Phoenix.LiveView.Rendered.t()
  def panel(assigns) do
    ~H"""
    <Card.card id="series-file-correction" class={"space-y-4 p-5 #{@class}"}>
      <h2
        id={"series-correction-heading-#{@selected_item.file_id}"}
        tabindex="-1"
        phx-mounted={JS.focus()}
        class="text-lg font-semibold break-all"
      >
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
      <p :if={@selected_item.availability != :available} id="series-file-unavailable">
        {gettext(
          "Este archivo no está disponible. Podrás corregirlo cuando vuelva a aparecer en un escaneo."
        )}
      </p>
      <div :if={@selected_item.availability == :available} class="space-y-4">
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
          <div class="min-w-48 flex-1">
            <.input
              field={@search_form[:query]}
              phx-debounce="300"
              label={gettext("Buscar serie en TMDb")}
              disabled={@saving?}
            />
          </div>
          <Button.button disabled={@saving? || @searching?} class="mb-2">
            {gettext("Buscar")}
          </Button.button>
        </.form>
        <p :if={@searching?} role="status">{gettext("Buscando series…")}</p>
        <div
          :if={@candidates != []}
          id="series-candidates"
          class="grid grid-cols-2 gap-2 sm:grid-cols-3"
        >
          <ReviewComponents.candidate_card
            :for={candidate <- @candidates}
            id={"series-candidate-#{candidate.provider_id}"}
            candidate={candidate}
            icon="hero-tv"
            event="choose"
            selected?={candidate.provider_id == @series_id}
            disabled={@saving?}
          />
        </div>
        <div :if={@series_id} class="space-y-4">
          <p>{gettext("Serie seleccionada:")} {@series_title}</p>
          <.form
            for={@season_form}
            id="series-season-form"
            phx-change="season"
            phx-submit="season"
          >
            <.input
              type="number"
              field={@season_form[:number]}
              label={gettext("Temporada")}
              min="0"
              phx-debounce="500"
              disabled={@saving?}
            />
          </.form>
          <p :if={@season_loading?} role="status">{gettext("Cargando temporada…")}</p>
          <p :if={@missing_episodes != []} id="series-missing-episodes" role="status">
            {gettext("TMDb no tiene estos episodios en esta temporada: %{numbers}",
              numbers: Enum.join(@missing_episodes, ", ")
            )}
          </p>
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
                  checked={episode.checked}
                  disabled={@saving?}
                  class="size-5 shrink-0 accent-accent focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-accent"
                />
                <span>{episode.number}. {episode.title}</span>
              </label>
            </div>
            <Button.button disabled={@saving? || @season_number == nil || @episode_numbers == []}>
              {save_label(@saving?, @selected_item.reviewable?)}
            </Button.button>
          </.form>
        </div>
      </div>
      <p
        :if={@feedback}
        id="series-review-feedback"
        role="status"
        class="rounded-md border border-accent/30 p-4 text-accent-soft"
      >
        {@feedback}
      </p>
      <Button.button
        :if={@selected_item.availability == :available}
        phx-click="unidentified"
        disabled={@saving?}
        variant="outline"
      >
        {gettext("Marcar sin identificar")}
      </Button.button>
    </Card.card>
    """
  end

  defp save_label(true, _), do: gettext("Guardando…")
  defp save_label(false, true), do: gettext("Guardar y siguiente")
  defp save_label(false, false), do: gettext("Guardar")
end
