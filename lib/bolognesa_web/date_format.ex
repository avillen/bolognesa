defmodule BolognesaWeb.DateFormat do
  @moduledoc "Formats dates in the current interface language, such as `19 nov 2026`."
  use Gettext, backend: BolognesaWeb.Gettext

  @type value :: Date.t() | DateTime.t() | NaiveDateTime.t()

  @doc "Day, abbreviated month and year."
  @spec date(value()) :: String.t()
  def date(value), do: format(value, "%-d %b %Y")

  @doc "Like `date/1`, followed by the UTC time."
  @spec date_time(DateTime.t()) :: String.t()
  def date_time(value), do: format(value, "%-d %b %Y %H:%M UTC")

  defp format(value, pattern),
    do: Calendar.strftime(value, pattern, abbreviated_month_names: &month/1)

  defp month(1), do: pgettext("month", "ene")
  defp month(2), do: pgettext("month", "feb")
  defp month(3), do: pgettext("month", "mar")
  defp month(4), do: pgettext("month", "abr")
  defp month(5), do: pgettext("month", "may")
  defp month(6), do: pgettext("month", "jun")
  defp month(7), do: pgettext("month", "jul")
  defp month(8), do: pgettext("month", "ago")
  defp month(9), do: pgettext("month", "sep")
  defp month(10), do: pgettext("month", "oct")
  defp month(11), do: pgettext("month", "nov")
  defp month(12), do: pgettext("month", "dic")
end
