defmodule Bolognesa.Libraries.Infrastructure.Jobs.Workers.ScheduledScanWorker do
  @moduledoc "Cron boundary that requests the scheduled scan of every library."

  use Oban.Worker,
    queue: :library_scans,
    max_attempts: 3,
    unique: [period: :infinity, states: :incomplete]

  alias Bolognesa.Libraries

  @impl Oban.Worker
  def perform(_job), do: Libraries.start_scheduled_scans()
end
