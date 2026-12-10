defmodule BolognesaWeb.Series.Episode.Reducer.AssignWatched do
  @moduledoc "Assigns the account's watched dates and play counts of the episode's parts."
  import Phoenix.Component, only: [assign: 3]
  alias Bolognesa.Series
  alias Bolognesa.Series.Domain.ReadModels.EntryStatus

  @spec call(Phoenix.LiveView.Socket.t(), [EntryStatus.t()]) :: Phoenix.LiveView.Socket.t()
  def call(socket, entries) do
    watched = Enum.filter(entries, & &1.last_watched_at)

    socket
    |> assign(:watched_at, Map.new(watched, &{&1.part_number, &1.last_watched_at}))
    |> assign(:play_counts, Map.new(entries, &{&1.part_number, &1.play_count}))
  end

  @doc "Rereads the episode's watched or played entries, keeping the current ones when it fails."
  @spec reload(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def reload(%{assigns: %{content_ref: {:episode, id}}} = socket) do
    case Series.list_watched_entries(socket.assigns.current_scope.actor, {:episode, id}) do
      {:ok, watched} -> call(socket, watched)
      {:error, _reason} -> socket
    end
  end
end
