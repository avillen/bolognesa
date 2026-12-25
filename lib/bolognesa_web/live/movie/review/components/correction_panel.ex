defmodule BolognesaWeb.Movie.Review.Components.CorrectionPanel do
  @moduledoc false
  use BolognesaWeb, :html
  alias BolognesaWeb.ReviewComponents

  attr :selected_item, :any, required: true
  attr :form, :any, required: true
  attr :candidates, :list, required: true
  attr :choice, :any, required: true, doc: "`{:poster, candidate}`, `{:id, tmdb_id}` or `nil`"
  attr :searching?, :boolean, required: true
  attr :saving?, :boolean, required: true
  attr :feedback, :string, default: nil
  attr :class, :string, default: nil

  @spec panel(map()) :: Phoenix.LiveView.Rendered.t()
  def panel(assigns) do
    ~H"""
    <Card.card id="correction-file" class={"space-y-4 p-5 #{@class}"}>
      <h2
        id={"correction-heading-#{@selected_item.file_id}"}
        tabindex="-1"
        phx-mounted={JS.focus()}
        class="text-lg font-semibold break-all"
      >
        {gettext("Corregir")} {@selected_item.filename}
      </h2>
      <p :if={@selected_item.movie_title} id="correction-current-movie">
        {gettext("Actual:")} {@selected_item.movie_title}
      </p>
      <p :if={@selected_item.availability != :available} id="correction-unavailable">
        {gettext(
          "Este archivo no está disponible. Podrás corregirlo cuando vuelva a aparecer en un escaneo."
        )}
      </p>
      <div :if={@selected_item.availability == :available} class="space-y-4">
        <.form
          for={@form}
          id="correction-form"
          phx-change="search"
          phx-submit="search"
          class="flex flex-wrap gap-2 items-end"
        >
          <div class="min-w-48 flex-1">
            <.input
              field={@form[:query]}
              phx-debounce="300"
              id="correction-query"
              type="search"
              label={gettext("Buscar en TMDb")}
              disabled={@saving?}
            />
          </div>
          <Button.button id="correction-search" disabled={@saving? || @searching?} class="mb-2">
            {gettext("Buscar")}
          </Button.button>
        </.form>
        <p :if={@searching?} role="status">{gettext("Buscando…")}</p>
        <div
          :if={@candidates != []}
          id="correction-candidates"
          class="grid grid-cols-2 gap-2 sm:grid-cols-3"
        >
          <ReviewComponents.candidate_card
            :for={candidate <- @candidates}
            id={"candidate-#{candidate.provider_id}"}
            candidate={candidate}
            icon="hero-film"
            event="choose_candidate"
            selected?={chosen?(@choice, candidate)}
            disabled={@saving?}
          />
        </div>
        <p :if={@choice} id="correction-choice" role="status">
          {gettext("Se guardará: %{title}", title: choice_label(@choice))}
        </p>
        <Button.button
          id="correction-submit"
          type="button"
          phx-click="correct"
          disabled={@saving? || is_nil(@choice)}
        >
          {save_label(@saving?, @selected_item.reviewable?)}
        </Button.button>
        <details id="correction-by-id" phx-mounted={JS.ignore_attributes("open")}>
          <summary class="min-h-11 cursor-pointer text-sm text-muted">
            {gettext("¿No aparece? Indica su ID de TMDb")}
          </summary>
          <.form for={@form} id="correction-choice-form" phx-change="choose_id" phx-submit="correct">
            <.input
              field={@form[:tmdb_id]}
              id="correction-tmdb-id"
              type="number"
              label={gettext("ID de TMDb")}
              min="1"
              disabled={@saving?}
            />
          </.form>
        </details>
      </div>
      <p
        :if={@feedback}
        id="review-feedback"
        role="status"
        class="rounded-md border border-accent/30 p-4 text-accent-soft"
      >
        {@feedback}
      </p>
      <Button.button
        :if={@selected_item.availability == :available}
        id="correction-unidentified"
        type="button"
        phx-click="unidentified"
        disabled={@saving?}
        variant="outline"
      >
        {gettext("Marcar sin identificar")}
      </Button.button>
    </Card.card>
    """
  end

  defp chosen?({:poster, chosen}, candidate), do: chosen.provider_id == candidate.provider_id
  defp chosen?({:id, id}, candidate), do: id == candidate.provider_id
  defp chosen?(nil, _), do: false

  defp choice_label({:poster, candidate}), do: "#{candidate.title} #{candidate.year}"
  defp choice_label({:id, id}), do: gettext("película con ID de TMDb %{id}", id: id)

  defp save_label(true, _), do: gettext("Guardando…")
  defp save_label(false, true), do: gettext("Guardar y siguiente")
  defp save_label(false, false), do: gettext("Guardar")
end
