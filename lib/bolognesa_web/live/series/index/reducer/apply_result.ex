defmodule BolognesaWeb.Series.Index.Reducer.ApplyResult do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  alias BolognesaWeb.LiveSupport.Catalog

  @spec call(Phoenix.LiveView.Socket.t(), reference(), term()) :: Phoenix.LiveView.Socket.t()
  def call(socket, request_id, result),
    do:
      Catalog.apply_result(
        socket,
        :series,
        request_id,
        result,
        gettext("No se pudo cargar el catálogo.")
      )
end
