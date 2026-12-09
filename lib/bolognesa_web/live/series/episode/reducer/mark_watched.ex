defmodule BolognesaWeb.Series.Episode.Reducer.MarkWatched do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.LiveView, only: [put_flash: 3]
  alias Bolognesa.Series
  alias Bolognesa.Series.Domain.ValueObjects.Entry
  alias BolognesaWeb.Series.Episode.Reducer.AssignWatched

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{detail: detail, active_part: part}} = socket) do
    actor = socket.assigns.current_scope.actor
    id = detail.episode.id
    entry = %Entry{episode_id: id, part_number: part}

    with :ok <- Series.mark_entries_watched(actor, {:entry, entry}),
         {:ok, watched} <- Series.list_watched_entries(actor, {:episode, id}) do
      socket
      |> AssignWatched.call(watched)
      |> put_flash(:info, gettext("Marcado como visto."))
    else
      {:error, _reason} ->
        put_flash(socket, :error, gettext("No se pudo actualizar el estado de visto."))
    end
  end
end
