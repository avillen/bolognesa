defmodule BolognesaWeb.ReviewComponents do
  @moduledoc "Pieces that the movie and series review screens render identically."
  use BolognesaWeb, :html
  alias BolognesaWeb.MediaComponents

  attr :queue, :atom, required: true, values: [:review, :other]
  attr :path, :any, required: true, doc: "function from a queue to its first page"

  @spec queue_nav(map()) :: Phoenix.LiveView.Rendered.t()
  def queue_nav(assigns) do
    ~H"""
    <nav aria-label={gettext("Vistas de revisión")} class="flex gap-2">
      <.link
        :for={{queue, label} <- [review: gettext("Por revisar"), other: gettext("Otros")]}
        id={"review-queue-#{queue}"}
        patch={@path.(queue)}
        aria-current={if @queue == queue, do: "page"}
        class={button_variant(%{variant: "nav"})}
      >{label}</.link>
    </nav>
    """
  end

  attr :id, :string, required: true
  attr :candidate, :any, required: true, doc: "provider search result of either context"
  attr :icon, :string, required: true, doc: "placeholder shown without a poster"
  attr :event, :string, required: true
  attr :selected?, :boolean, required: true
  attr :disabled, :boolean, required: true

  @doc "Search result with its poster; pressing it chooses the title."
  @spec candidate_card(map()) :: Phoenix.LiveView.Rendered.t()
  def candidate_card(assigns) do
    ~H"""
    <Button.button
      id={@id}
      type="button"
      phx-click={@event}
      phx-value-id={@candidate.provider_id}
      aria-pressed={to_string(@selected?)}
      disabled={@disabled}
      variant="outline"
      class="h-auto min-w-0 flex-col items-stretch justify-start whitespace-normal p-2 text-left font-normal aria-pressed:border-accent aria-pressed:bg-primary/10"
    >
      <div class="poster-art media-poster-art">
        <div class="media-art-fallback" aria-hidden="true">
          <.icon name={@icon} class="size-9" />
        </div>
        <img
          :if={@candidate.poster_path}
          id={"#{@id}-poster"}
          phx-hook="ImageFallback"
          phx-update="ignore"
          src={MediaComponents.tmdb_image_url(@candidate.poster_path, "w185")}
          alt=""
          loading="lazy"
          class="absolute inset-0 size-full object-cover"
        />
      </div>
      <span class="break-words">{@candidate.title} {@candidate.year}</span>
    </Button.button>
    """
  end

  @doc "Text for the failure reasons that movies and series share."
  @spec failure_label(String.t()) :: String.t()
  def failure_label("unusable_name"), do: gettext("Nombre de archivo no interpretable")
  def failure_label("not_configured"), do: gettext("TMDb sin configurar")
  def failure_label("rate_limited"), do: gettext("TMDb limitó las solicitudes")
  def failure_label("provider_unavailable"), do: gettext("TMDb no disponible")
  def failure_label("unauthorized"), do: gettext("Token de TMDb rechazado")
  def failure_label("invalid_response"), do: gettext("TMDb devolvió una respuesta no válida")
  def failure_label("attempts_exhausted"), do: gettext("Se agotaron los reintentos")

  def failure_label("unexpected_failure"),
    do: gettext("La identificación falló de forma inesperada")

  def failure_label(_), do: gettext("La identificación necesita revisión")
end
