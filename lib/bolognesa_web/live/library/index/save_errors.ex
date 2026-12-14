defmodule BolognesaWeb.Library.Index.SaveErrors do
  @moduledoc "Screen-local messages for a library that could not be saved."
  use Gettext, backend: BolognesaWeb.Gettext

  @spec message(atom()) :: String.t()
  def message(:duplicate_source),
    do:
      gettext(
        "Esta carpeta ya está registrada. Usa la biblioteca existente o elige otra carpeta."
      )

  def message(:source_inaccessible),
    do:
      gettext(
        "No se puede leer la carpeta. Comprueba que la ruta sea absoluta, esté bien escrita y que la carpeta exista y tenga permisos de lectura para Bolognesa. En Docker, usa la ruta de destino del montaje dentro del contenedor."
      )

  def message(:source_outside_roots),
    do:
      gettext(
        "La carpeta está fuera de las ubicaciones permitidas. Elige una carpeta dentro de BOLOGNESA_LIBRARY_ROOTS o pide al administrador que revise esa configuración. En Docker, debe coincidir con la ruta de destino del montaje dentro del contenedor."
      )

  def message(:invalid_name), do: gettext("Introduce un nombre válido.")
  def message(:invalid_content_type), do: gettext("Selecciona películas, series o música.")

  def message(:not_found), do: gettext("No se encontró la biblioteca.")

  def message(:invalid_path),
    do:
      gettext(
        "Introduce una ruta absoluta válida. Comprueba cómo está escrita; en Docker, usa la ruta dentro del contenedor."
      )

  def message(_),
    do:
      gettext(
        "No se ha podido guardar la biblioteca por un error inesperado. Si persiste, informa de la versión de Bolognesa, la hora del fallo y los pasos para reproducirlo. Omite credenciales, rutas privadas y nombres de archivos."
      )
end
