defmodule BolognesaWeb.Series.Season.Components.SeasonWatchedAction do
  @moduledoc false
  use BolognesaWeb, :html

  # An action, not a toggle: marking is one-way and the loaded page cannot tell if every episode is watched.
  @spec season_watched_action(map()) :: Phoenix.LiveView.Rendered.t()
  def season_watched_action(assigns) do
    ~H"""
    <Button.button
      id="season-watched-action"
      type="button"
      phx-click="mark_season_watched"
      variant="outline"
      class="watched-toggle"
      aria-label={gettext("Marcar temporada como vista")}
    >
      <.icon name="hero-check" class="size-4" />
      <span class="watched-toggle-label">{gettext("Marcar vista")}</span>
    </Button.button>
    """
  end
end
