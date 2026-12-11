defmodule BolognesaWeb.Series.SeasonLabel do
  @moduledoc "How a season is named on screen; season 0 holds the specials."
  use Gettext, backend: BolognesaWeb.Gettext

  @spec label(non_neg_integer()) :: String.t()
  def label(0), do: gettext("Especiales")
  def label(number), do: gettext("Temporada %{value0}", value0: number)
end
