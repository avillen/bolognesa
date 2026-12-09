defmodule BolognesaWeb.LiveSupport.PlaybackStartHintTest do
  use ExUnit.Case, async: true

  alias BolognesaWeb.LiveSupport.PlaybackStartHint

  test "a valid hint is split from the capability report" do
    raw = %{"version" => 1, "initial" => %{"position_ms" => 5_000, "paused" => true}}

    assert {%{"version" => 1} = report, %{position_ms: 5_000, paused: true}} =
             PlaybackStartHint.split(raw, 60_000)

    refute Map.has_key?(report, "initial")
  end

  test "a report without a hint is returned untouched" do
    raw = %{"version" => 1}
    assert {^raw, nil} = PlaybackStartHint.split(raw, 60_000)
  end

  test "an invalid hint is dropped but the report is kept" do
    invalid = [
      %{"position_ms" => -1, "paused" => false},
      %{"position_ms" => 2_147_483_648, "paused" => false},
      %{"position_ms" => "10", "paused" => false},
      %{"position_ms" => 10, "paused" => "no"},
      %{"position_ms" => 10, "paused" => false, "file_id" => 7},
      %{"position_ms" => 10},
      "start"
    ]

    for initial <- invalid do
      assert {%{"version" => 1} = report, nil} =
               PlaybackStartHint.split(%{"version" => 1, "initial" => initial}, nil)

      refute Map.has_key?(report, "initial")
    end
  end

  test "a position at or past the duration is dropped, any position passes without one" do
    hint = %{"position_ms" => 60_000, "paused" => false}

    assert {_, nil} = PlaybackStartHint.split(%{"initial" => hint}, 60_000)
    assert {_, %{position_ms: 60_000}} = PlaybackStartHint.split(%{"initial" => hint}, nil)
    assert {_, %{position_ms: 60_000}} = PlaybackStartHint.split(%{"initial" => hint}, 60_001)
  end

  test "an oversized envelope is left whole so the report itself is rejected" do
    raw = %{
      "initial" => %{"position_ms" => 1, "paused" => false},
      "padding" => String.duplicate("a", 9_000)
    }

    assert {^raw, nil} = PlaybackStartHint.split(raw, 60_000)
  end
end
