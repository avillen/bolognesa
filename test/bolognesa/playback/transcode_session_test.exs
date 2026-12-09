defmodule Bolognesa.Playback.TranscodeSessionTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Playback.Domain.ReadModels.TranscodeSession

  test "every reason a caller can give is also a reportable closure reason" do
    stop = TranscodeSession.stop_reasons()
    close = TranscodeSession.close_reasons()

    assert stop -- close == []
    assert Enum.uniq(close) == close
  end

  test "closures the server decides itself are reportable but not accepted from callers" do
    for reason <- [:session_replaced, :logout, :idle_timeout, :storage_limit, :ffmpeg_failed] do
      assert reason in TranscodeSession.close_reasons()
      refute reason in TranscodeSession.stop_reasons()
    end
  end
end
