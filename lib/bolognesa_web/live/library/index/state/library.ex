defmodule BolognesaWeb.Library.Index.State.Library do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.Scan
  alias Bolognesa.Libraries.Domain.ReadModels.Scans.InspectionCounts
  alias Bolognesa.Libraries.Domain.ReadModels.Scans.ScanStatus
  alias BolognesaWeb.DateFormat

  @type t :: %__MODULE__{
          id: Library.id(),
          name: String.t(),
          path: String.t(),
          content_type: Library.content_type(),
          content_type_label: String.t(),
          icon: String.t(),
          state: atom(),
          state_label: String.t(),
          error: String.t() | nil,
          last_completed_at: String.t() | nil,
          inspection_summary: String.t(),
          inspection_counts: InspectionCounts.t(),
          in_progress_count: non_neg_integer(),
          inspection_failure_reasons: list(map()),
          files_discovered: non_neg_integer(),
          attempt: non_neg_integer(),
          active?: boolean(),
          inspection_active?: boolean(),
          button_label: String.t()
        }

  defstruct [
    :id,
    :name,
    :path,
    :content_type,
    :content_type_label,
    :icon,
    :state,
    :state_label,
    :error,
    :last_completed_at,
    :inspection_summary,
    :inspection_counts,
    :in_progress_count,
    :inspection_failure_reasons,
    files_discovered: 0,
    attempt: 0,
    active?: false,
    inspection_active?: false,
    button_label: ""
  ]

  @doc "A library that has not reported a scan or inspection yet."
  @spec unscanned(Library.t()) :: t()
  def unscanned(library), do: from_domain(library, %ScanStatus{library_id: library.id})

  @doc "Label and value of every content type a library can have, for a select."
  @spec content_type_options() :: [{String.t(), Library.content_type()}]
  def content_type_options do
    for type <- [:movie, :series, :music], do: {content_type_label(type), type}
  end

  @spec from_domain(Library.t(), ScanStatus.t(), InspectionCounts.t()) :: t()
  def from_domain(library, status, counts \\ %InspectionCounts{}) do
    scan = status.latest_scan

    %__MODULE__{
      id: library.id,
      name: library.name,
      path: library.path,
      content_type: library.content_type,
      content_type_label: content_type_label(library.content_type),
      icon: icon(library.content_type),
      state: state(scan),
      state_label: label(state(scan)),
      active?: scan != nil and Scan.active?(scan),
      files_discovered: if(scan, do: scan.files_discovered, else: 0),
      attempt: if(scan, do: scan.attempt, else: 0),
      error: failure(scan),
      last_completed_at: format_date(status.last_completed_at),
      inspection_counts: counts,
      in_progress_count: counts.pending + counts.running,
      inspection_summary: summary(counts),
      inspection_failure_reasons: failure_reasons(counts),
      inspection_active?: counts.pending + counts.running > 0,
      button_label:
        if(state(scan) == :failed, do: gettext("Reintentar"), else: gettext("Escanear"))
    }
  end

  defp icon(:movie), do: "hero-film"
  defp icon(:series), do: "hero-tv"
  defp icon(:music), do: "hero-musical-note"

  defp content_type_label(:movie), do: gettext("Películas")
  defp content_type_label(:series), do: gettext("Series")
  defp content_type_label(:music), do: gettext("Música")

  defp summary(counts) do
    gettext(
      "Análisis: %{pending}, %{running}, %{succeeded}, %{failed}",
      pending: ngettext("%{count} pendiente", "%{count} pendientes", counts.pending),
      running: ngettext("%{count} en curso", "%{count} en curso", counts.running),
      succeeded: ngettext("%{count} correcto", "%{count} correctos", counts.succeeded),
      failed:
        ngettext(
          "%{count} análisis técnico con error",
          "%{count} análisis técnicos con error",
          counts.failed
        )
    ) <>
      uninspected_summary(counts.uninspected)
  end

  defp uninspected_summary(0), do: ""

  defp uninspected_summary(count),
    do: ngettext(", %{count} sin analizar", ", %{count} sin analizar", count)

  defp failure_reasons(counts) do
    counts.failure_reasons
    |> Enum.sort_by(fn {reason, _count} -> to_string(reason) end)
    |> Enum.map(fn {reason, count} ->
      %{reason: reason, count: count, label: inspection_message(reason)}
    end)
  end

  defp inspection_message(:source_changed), do: gettext("El archivo cambió desde el escaneo")
  defp inspection_message(:source_inaccessible), do: gettext("No se puede acceder al archivo")

  defp inspection_message(:unsafe_entry),
    do: gettext("La entrada no se puede analizar de forma segura")

  defp inspection_message(:unreadable), do: gettext("No se pudo leer el archivo")
  defp inspection_message(:unsupported), do: gettext("Formato no admitido")
  defp inspection_message(:timeout), do: gettext("Se agotó el tiempo de análisis")
  defp inspection_message(:tool_unavailable), do: gettext("Herramienta de análisis no disponible")

  defp inspection_message(:invalid_output),
    do: gettext("No se pudieron interpretar los datos técnicos")

  defp inspection_message(:storage_unavailable), do: gettext("Almacenamiento no disponible")
  defp inspection_message(:attempts_exhausted), do: gettext("Se agotaron los reintentos")

  defp inspection_message(:unexpected_failure),
    do: gettext("Error inesperado durante el análisis")

  defp inspection_message(_), do: gettext("No se pudo completar el análisis")

  defp state(nil), do: :not_scanned
  defp state(scan), do: scan.state
  defp label(:not_scanned), do: gettext("Pendiente de escaneo")
  defp label(:queued), do: gettext("En cola")
  defp label(:running), do: gettext("Escaneando")
  defp label(:retrying), do: gettext("Esperando reintento")
  defp label(:completed), do: gettext("Escaneo completado")
  defp label(:failed), do: gettext("Escaneo interrumpido")
  defp format_date(nil), do: nil
  defp format_date(date), do: DateFormat.date_time(date)
  defp failure(%Scan{failure_reason: reason}) when reason != nil, do: message(reason)
  defp failure(_), do: nil
  defp message(:source_inaccessible), do: gettext("No se puede leer la carpeta de origen.")

  defp message(:source_outside_roots),
    do: gettext("La carpeta está fuera de las ubicaciones permitidas.")

  defp message(:source_changed),
    do: gettext("La carpeta cambió durante el escaneo. Vuelve a intentarlo.")

  defp message(:entry_unreadable),
    do:
      gettext(
        "No se pudo leer todo el contenido de la carpeta. Comprueba los permisos de lectura y pulsa Reintentar."
      )

  defp message(:unsafe_entry),
    do: gettext("La carpeta contiene un enlace o una entrada que no se puede escanear.")

  defp message(:storage_unavailable),
    do: gettext("El almacenamiento está temporalmente indisponible.")

  defp message(:timeout), do: gettext("El escaneo superó el tiempo disponible.")

  defp message(:attempts_exhausted),
    do: gettext("Se agotaron los intentos automáticos. Puedes reintentar.")

  defp message(_), do: gettext("No se pudo completar el escaneo. Puedes reintentar.")
end
