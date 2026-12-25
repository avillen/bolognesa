defmodule BolognesaWeb.Movie.Review.Components.ReviewItem do
  @moduledoc false
  use BolognesaWeb, :html
  alias BolognesaWeb.Movie.Review.Paths
  alias BolognesaWeb.ReviewComponents

  attr :dom_id, :string, required: true
  attr :item, :map, required: true
  attr :page, :integer, required: true
  attr :queue, :atom, required: true
  attr :active?, :boolean, required: true
  attr :saving?, :boolean, required: true

  @spec item(map()) :: Phoenix.LiveView.Rendered.t()
  def item(assigns) do
    ~H"""
    <Card.card
      tag="article"
      id={@dom_id}
      class="p-5 aria-[current=true]:border-accent"
      aria-current={if @active?, do: "true"}
    >
      <p class="font-semibold break-all">{@item.filename}</p>
      <p>
        {state_label(@item.state)}
        <span
          :if={@item.state != :pending && @item.failure_reason}
          id={"review-failure-#{@item.file_id}"}
        >
          · {failure_label(@item.failure_reason)}
        </span>
      </p>
      <p :if={@item.movie_title}>{@item.movie_title}</p>
      <p :if={@item.availability == :missing}>{gettext("Archivo no disponible")}</p>
      <div :if={@item.availability == :available} class="mt-3 flex flex-wrap gap-2">
        <.link
          :if={!@saving?}
          id={"review-select-#{@item.file_id}"}
          patch={Paths.review(@queue, @page, @item.file_id)}
          class={button_variant(%{variant: "outline"})}
        >{gettext("Corregir")}</.link>
        <Button.button
          :if={!@item.manual?}
          id={"review-retry-#{@item.file_id}"}
          type="button"
          phx-click="retry"
          phx-value-file_id={@item.file_id}
          disabled={@saving?}
          variant="outline"
        >{gettext("Reintentar identificación")}</Button.button>
      </div>
    </Card.card>
    """
  end

  defp state_label(:pending), do: gettext("Pendiente")
  defp state_label(:failed), do: "Error"
  defp state_label(:unmatched), do: gettext("Sin coincidencia")
  defp state_label(:manual_unidentified), do: gettext("Sin identificar manualmente")
  defp state_label(:automatic), do: gettext("Revisar coincidencia")
  defp state_label(_), do: gettext("Revisión")

  defp failure_label("not_found"), do: gettext("TMDb no encontró la película")
  defp failure_label(reason), do: ReviewComponents.failure_label(reason)
end
