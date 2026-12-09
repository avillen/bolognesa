defmodule Bolognesa.Playback.TechnicalTrackTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack

  test "frame rate is the stored fraction as frames per second" do
    assert track_rate("30/1") == 30.0
    assert_in_delta track_rate("30000/1001"), 29.97, 0.001
  end

  test "an absent or malformed frame rate has no value" do
    for rate <- [nil, "", "30", "0/1", "30/0", "a/b", "30/1/2", "30.5/1"] do
      assert track_rate(rate) == nil
    end
  end

  defp track_rate(rate),
    do: TechnicalTrack.frame_rate(%TechnicalTrack{kind: :video, frame_rate: rate})
end
