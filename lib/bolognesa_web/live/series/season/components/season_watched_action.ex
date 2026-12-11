defmodule BolognesaWeb.Series.Season.Components.SeasonWatchedAction do
  @moduledoc false
  use BolognesaWeb, :html

  # One-way: the loaded page cannot tell whether every episode is watched, so it always starts unpressed.
  @spec season_watched_action(map()) :: Phoenix.LiveView.Rendered.t()
  def season_watched_action(assigns) do
    ~H"""
    <Button.button
      id="season-watched-action"
      type="button"
      phx-click="mark_season_watched"
      variant="outline"
      class="watched-toggle"
      aria-pressed="false"
      aria-label={gettext("Marcar temporada como vista")}
    >
      <.icon name="hero-check" class="size-4" /> {gettext("Temporada vista")}
    </Button.button>
    """
  end
end
