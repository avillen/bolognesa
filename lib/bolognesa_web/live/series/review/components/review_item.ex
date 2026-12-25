defmodule BolognesaWeb.Series.Review.Components.ReviewItem do
  @moduledoc false
  use BolognesaWeb, :html
  alias BolognesaWeb.Series.Review.Paths

  attr :id, :string, required: true
  attr :item, :any, required: true
  attr :page, :integer, required: true
  attr :queue, :atom, required: true
  attr :active?, :boolean, required: true
  attr :saving?, :boolean, required: true

  @spec review_item(map()) :: Phoenix.LiveView.Rendered.t()
  def review_item(assigns) do
    ~H"""
    <Card.card
      tag="article"
      id={@id}
      class="p-5 aria-[current=true]:border-accent"
      aria-current={if @active?, do: "true"}
    >
      <p class="font-semibold break-all">{@item.filename}</p>
      <p>
        {state_label(@item.state)}
        <span :if={@item.state != :pending && @item.failure_reason}>
          · {failure_label(@item.failure_reason)}
        </span>
      </p>
      <p :if={@item.episode_numbers != []}>
        {@item.series_title} {gettext("· temporada")} {@item.season_number} {gettext("· episodios")} {Enum.join(
          @item.episode_numbers,
          ", "
        )}
      </p>
      <p :if={@item.availability == :missing}>{gettext("Archivo no disponible")}</p>
      <div :if={@item.availability == :available} class="mt-3 flex flex-wrap gap-2">
        <.link
          :if={!@saving?}
          patch={Paths.review(@queue, @page, @item.file_id)}
          class={button_variant(%{variant: "outline"})}
        >{gettext("Corregir")}</.link>
        <Button.button
          :if={!@item.manual?}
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
  defp state_label(_), do: gettext("Revisar identificación")

  defp failure_label("incomplete_episodes"),
    do: gettext("TMDb no contiene todos los episodios indicados")

  defp failure_label("unusable_name"), do: gettext("Nombre de archivo no interpretable")
  defp failure_label("ambiguous_name"), do: gettext("El nombre indica episodios de forma ambigua")

  defp failure_label("invalid_episode_numbers"),
    do: gettext("La numeración de episodios no es válida")

  defp failure_label("too_many_episodes"), do: gettext("El nombre indica demasiados episodios")
  defp failure_label("ambiguous_series"), do: gettext("Varias series coinciden con el nombre")
  defp failure_label("no_match"), do: gettext("No se encontró ninguna serie con ese nombre")
  defp failure_label("not_configured"), do: gettext("TMDb sin configurar")
  defp failure_label("rate_limited"), do: gettext("TMDb limitó las solicitudes")
  defp failure_label("provider_unavailable"), do: gettext("TMDb no disponible")
  defp failure_label("unauthorized"), do: gettext("Token de TMDb rechazado")
  defp failure_label("invalid_response"), do: gettext("TMDb devolvió una respuesta no válida")
  defp failure_label("not_found"), do: gettext("TMDb no encontró la serie o la temporada")
  defp failure_label("attempts_exhausted"), do: gettext("Se agotaron los reintentos")

  defp failure_label("unexpected_failure"),
    do: gettext("La identificación falló de forma inesperada")

  defp failure_label(_), do: gettext("La identificación necesita revisión")
end
