defmodule Bolognesa.Libraries.Infrastructure.Jobs.ScanSchedule do
  @moduledoc "Turns the configured cron expression (UTC) into Oban's `:cron` option."

  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.ScheduledScanWorker
  alias Oban.Cron.Expression

  @type cron :: false | [crontab: [{String.t(), module()}]]

  @doc "An empty expression disables scheduled scans."
  @spec parse(String.t()) :: {:ok, cron()} | {:error, String.t()}
  def parse(value) do
    case String.trim(value) do
      "" -> {:ok, false}
      expression -> parse_expression(expression)
    end
  end

  defp parse_expression(expression) do
    case Expression.parse(expression) do
      {:ok, _parsed} -> {:ok, [crontab: [{expression, ScheduledScanWorker}]]}
      {:error, error} -> {:error, Exception.message(error)}
    end
  end
end
