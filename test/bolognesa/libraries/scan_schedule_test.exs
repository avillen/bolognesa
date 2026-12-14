defmodule Bolognesa.Libraries.ScanScheduleTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Libraries.Infrastructure.Jobs.ScanSchedule
  alias Bolognesa.Libraries.Infrastructure.Jobs.Workers.ScheduledScanWorker

  test "schedules the worker with the default and with a custom expression" do
    for expression <- ["0 3 * * *", "30 */6 * * MON"] do
      assert ScanSchedule.parse(expression) ==
               {:ok, [crontab: [{expression, ScheduledScanWorker}]]}
    end
  end

  test "an empty expression disables the schedule" do
    assert ScanSchedule.parse("") == {:ok, false}
    assert ScanSchedule.parse("  ") == {:ok, false}
  end

  test "rejects invalid expressions" do
    for expression <- ["daily", "0 3 * *", "0 24 * * *"] do
      assert {:error, message} = ScanSchedule.parse(expression)
      assert is_binary(message)
    end
  end
end
