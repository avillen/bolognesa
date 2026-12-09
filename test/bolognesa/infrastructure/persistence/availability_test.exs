defmodule Bolognesa.Infrastructure.Persistence.AvailabilityTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Infrastructure.Persistence.Availability

  defp disconnected, do: fn -> raise DBConnection.ConnectionError, message: "closed" end
  defp failed_query, do: fn -> raise Postgrex.Error, message: "failed" end

  test "returns the operation result when it succeeds" do
    assert Availability.run(fn -> {:ok, 1} end) == {:ok, 1}
  end

  test "reports connection and query failures as unavailable by default" do
    assert Availability.run(disconnected()) == {:error, :unavailable}
    assert Availability.run(failed_query()) == {:error, :unavailable}
  end

  test "returns the configured unavailable value" do
    unavailable = {:error, :unavailable, 0}
    assert Availability.run(disconnected(), unavailable: unavailable) == unavailable
  end

  test "reraises failures the caller does not report" do
    connection_only = [failures: [:connection]]
    assert_raise Postgrex.Error, fn -> Availability.run(failed_query(), connection_only) end
    assert_raise ArgumentError, fn -> Availability.run(fn -> raise ArgumentError end) end
  end
end
