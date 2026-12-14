defmodule Bolognesa.Playback.SubtitlesTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Playback.Domain.ReadModels.SubtitleTrack
  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack
  alias Bolognesa.Playback.Domain.Services.SubtitleTiming

  @webvtt """
  WEBVTT

  NOTE kept as it is

  1
  00:00:01.000 --> 00:00:02.500
  Before the session

  00:59.000 --> 01:01:01.250 align:start
  Across the start

  01:00:10.000 --> 01:00:12.000
  Later
  """

  test "a session offset moves cues to its own time and drops the ones already over" do
    assert SubtitleTiming.shift(@webvtt, 0) == @webvtt

    assert SubtitleTiming.shift(@webvtt, 60_000) == """
           WEBVTT

           NOTE kept as it is

           00:00:00.000 --> 01:00:01.250 align:start
           Across the start

           00:59:10.000 --> 00:59:12.000
           Later
           """
  end

  test "text tracks are offered once extracted and image tracks are listed as unsupported" do
    tracks = [
      %TechnicalTrack{kind: :video, codec: "h264", index: 0},
      %TechnicalTrack{kind: :subtitle, codec: "subrip", index: 2, language: "spa"},
      %TechnicalTrack{kind: :subtitle, codec: "ass", index: 3, forced?: true},
      %TechnicalTrack{kind: :subtitle, codec: "hdmv_pgs_subtitle", index: 4, language: "eng"},
      %TechnicalTrack{kind: :subtitle, codec: "eia_608", index: 5}
    ]

    assert SubtitleTrack.offered(tracks, [3]) == [
             %SubtitleTrack{index: 3, language: nil, forced?: true, supported?: true},
             %SubtitleTrack{index: 4, language: "eng", forced?: false, supported?: false}
           ]
  end
end
