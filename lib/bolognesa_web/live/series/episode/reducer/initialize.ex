defmodule BolognesaWeb.Series.Episode.Reducer.Initialize do
  @moduledoc false
  use Gettext, backend: BolognesaWeb.Gettext
  import Phoenix.Component, only: [assign: 3]
  alias BolognesaWeb.LiveSupport.PlaybackAttempt

  @spec call(Phoenix.LiveView.Socket.t(), integer()) :: Phoenix.LiveView.Socket.t()
  def call(socket, id) do
    socket
    |> assign(:page_title, gettext("Series"))
    |> assign(:content_ref, {:episode, id})
    |> assign(:watched_attempt_id, nil)
    |> assign(:multi_episode?, false)
    |> assign(:detail, nil)
    |> assign(:watched_at, %{})
    |> assign(:play_counts, %{})
    |> assign(:requested_part, nil)
    |> assign(:active_part, nil)
    |> assign(:parts, [])
    |> assign(:part_versions, [])
    |> assign(:playback_versions, [])
    |> assign(:previous_target, nil)
    |> assign(:next_target, nil)
    |> assign(:loading?, true)
    |> assign(:error, nil)
    |> assign(:playback, PlaybackAttempt.new())
    |> assign(:resume_offer, nil)
  end
end
