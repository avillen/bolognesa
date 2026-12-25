defmodule Bolognesa.Libraries.SidecarNamesTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Libraries.Domain.Policies.SidecarSubtitles

  test "reads the language and forced mark, ignoring case outside the base" do
    names = ~w(Movie.srt Movie.es.srt Movie.SPA.VTT Movie.pt-BR.vtt Movie.es.FORCED.Srt)

    assert found(names, ["Movie.mkv"]) == [
             {"Movie", "Movie.srt", nil, false},
             {"Movie", "Movie.es.srt", "es", false},
             {"Movie", "Movie.SPA.VTT", "spa", false},
             {"Movie", "Movie.pt-BR.vtt", "pt-br", false},
             {"Movie", "Movie.es.FORCED.Srt", "es", true}
           ]
  end

  test "ignores names outside the convention" do
    names = ~w(Other.srt movie.srt Movie.forced.srt Movie.es.sdh.srt Movie.spanish.srt
      Movie.forced.es.srt Movie.es.ass Movie.srt.txt Movie.mkv)

    assert found(names, ["Movie.mkv"]) == []
  end

  test "a sidecar belongs to the video with the longest base that fits" do
    names = ~w(Movie.srt Movie.es.srt Movie.es.en.srt Movie.es.forced.srt)

    assert found(names, ["Movie.mkv", "Movie.es.mkv"]) == [
             {"Movie", "Movie.srt", nil, false},
             {"Movie", "Movie.es.forced.srt", "es", true},
             {"Movie.es", "Movie.es.srt", nil, false},
             {"Movie.es", "Movie.es.en.srt", "en", false}
           ]
  end

  test "keeps names that are not valid UTF-8" do
    base = <<"film-", 255>>

    assert found([base <> ".es.srt"], [base <> ".mkv"]) == [
             {base, base <> ".es.srt", "es", false}
           ]
  end

  defp found(names, videos) do
    for {base, sidecars} <- Enum.sort(SidecarSubtitles.by_video_base(names, videos)),
        sidecar <- sidecars,
        do: {base, sidecar.name, sidecar.language, sidecar.forced?}
  end
end
