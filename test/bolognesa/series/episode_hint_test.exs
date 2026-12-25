defmodule Bolognesa.Series.EpisodeHintTest do
  use ExUnit.Case, async: true
  alias Bolognesa.Series.Domain.ValueObjects.EpisodeHint
  alias Bolognesa.Series.Domain.ValueObjects.EpisodePart
  alias Bolognesa.Series.Domain.ValueObjects.EpisodeSuggestion

  test "manual part parsing preserves opaque filename bytes" do
    assert {:ok, 2} = EpisodePart.from_path(<<255>> <> " S01E01-part2.mp4")
  end

  test "recognizes consecutive parts without changing episode identity" do
    for {suffix, part} <- [{"-part1", 1}, {"-PART2.1080p", 2}, {"", nil}] do
      assert {:ok, hint} = EpisodeHint.from_path("Example (2024)/Season 1/S01E01#{suffix}.mp4")
      assert hint.episode_numbers == [1]
      assert Map.fetch!(hint, :part_number) == part
    end
  end

  test "rejects malformed and multi episode parts" do
    for suffix <- ["-part0", "-part101", "-part", "-part1-part2", "-part1x"] do
      assert {:error, :ambiguous_name} = EpisodeHint.from_path("Example S01E01#{suffix}.mp4")
    end

    assert {:error, :ambiguous_name} = EpisodeHint.from_path("Example S01E01E02-part1.mp4")
  end

  test "recognizes both conventions specials repetitions and inclusive ranges" do
    for {name, season, numbers} <- [
          {"Serie.Ejemplo.S01E02.mkv", 1, [2]},
          {"Serie Ejemplo 1x02.mp4", 1, [2]},
          {"Serie Ejemplo S00E01.mkv", 0, [1]},
          {"Serie Ejemplo S01E01E02.mkv", 1, [1, 2]},
          {"Serie Ejemplo S01E01-E03.mkv", 1, [1, 2, 3]},
          {"Serie Ejemplo 1x01-03.mkv", 1, [1, 2, 3]},
          {"Serie Ejemplo 1x01x02.mkv", 1, [1, 2]},
          {"Serie.Ejemplo.s01e02.1080p.WEB-DL.mkv", 1, [2]}
        ] do
      assert {:ok, hint} = EpisodeHint.from_path(name)
      assert hint.title == "Serie Ejemplo"
      assert hint.season_number == season
      assert hint.episode_numbers == numbers
    end
  end

  test "uses relative series folders and validates season folders" do
    for folder <- ["Season 1", "Temporada 1", "S01"] do
      assert {:ok, %{title: "Serie Ejemplo", year: 2001, episode_numbers: [2]}} =
               EpisodeHint.from_path("Serie Ejemplo (2001)/#{folder}/S01E02.mkv")
    end

    assert {:ok, %{title: "Serie", season_number: 0}} =
             EpisodeHint.from_path("Serie/Especiales/S00E01.mkv")

    assert {:error, :ambiguous_name} = EpisodeHint.from_path("Serie/Season 2/S01E02.mkv")
    assert {:error, :unusable_name} = EpisodeHint.from_path("S01E02.mkv")
  end

  test "rejects ambiguous invalid and excessive selections without guesses" do
    for name <- ["Serie S01E00.mkv", "Serie S01E03-E01.mkv", "Serie S01E01E01.mkv"] do
      assert {:error, :invalid_episode_numbers} = EpisodeHint.from_path(name)
    end

    assert {:error, :too_many_episodes} = EpisodeHint.from_path("Serie 1x01-101.mkv")
    assert {:error, :ambiguous_name} = EpisodeHint.from_path("Serie S01E01 S02E02.mkv")

    for name <- [
          "Serie S01E01S02E02.mkv",
          "Serie 1x01S02E02.mkv",
          "Serie S01E01E.mkv",
          "Serie S01E01-E.mkv"
        ] do
      assert {:error, _} = EpisodeHint.from_path(name)
    end

    assert {:error, :unusable_name} = EpisodeHint.from_path("Serie 123.mkv")
    assert {:error, :unusable_name} = EpisodeHint.from_path(<<255>>)
    assert {:error, :unusable_name} = EpisodeHint.from_path("/private/Serie/S01E01.mkv")
  end

  test "ignores video resolutions and codec names next to a marker" do
    for name <- ["Serie S01E01 [1920x1080].mkv", "Serie S01E01 DDP5.1x264.mkv"] do
      assert {:ok, %{title: "Serie", season_number: 1, episode_numbers: [1]}} =
               EpisodeHint.from_path(name)
    end

    assert {:ok, %{title: "Serie", part_number: 2}} =
             EpisodeHint.from_path("Serie 1920x1080 S01E01-part2.mkv")

    assert {:ok, 2} = EpisodePart.from_path("Serie 1920x1080 S01E01-part2.mkv")

    assert {:ok, %{season_number: 1, episode_numbers: [264]}} =
             EpisodeHint.from_path("Serie 1x264.mkv")
  end

  test "suggests the strict result when the name is identifiable" do
    assert %{title: "Serie Ejemplo", season_number: 1, episode_numbers: [2, 3]} =
             EpisodeSuggestion.from_path("Serie.Ejemplo.S01E02E03.mkv")
  end

  test "suggests a marker stuck to the title, which identification keeps rejecting" do
    assert {:error, :unusable_name} = EpisodeHint.from_path("TitleWords5x14.mkv")

    assert %{title: "Title Words", season_number: 5, episode_numbers: [14]} =
             EpisodeSuggestion.from_path("TitleWords5x14.mkv")

    for path <- [
          "Serie Ejemplo/TitleWords5x14.mkv",
          "Serie Ejemplo/Temporada 5/TitleWords5x14.mkv"
        ] do
      assert %{title: "Serie Ejemplo", season_number: 5, episode_numbers: [14]} =
               EpisodeSuggestion.from_path(path)
    end
  end

  test "does not read video resolutions or codecs as markers" do
    for name <- ["Serie Ejemplo 1920x1080.mkv", "Serie Ejemplo 5.1x264.mkv"] do
      assert %{season_number: nil, episode_numbers: []} = EpisodeSuggestion.from_path(name)
    end

    assert %{title: "Serie Ejemplo", season_number: 1, episode_numbers: [2]} =
             EpisodeSuggestion.from_path("Serie Ejemplo S01E02 1920x1080.mkv")
  end

  test "suggests only the title without a usable selection, or nothing" do
    assert %{title: "Serie Ejemplo", season_number: nil, episode_numbers: []} =
             EpisodeSuggestion.from_path("Serie Ejemplo S01E01 S02E02 extra.mkv")

    assert %{title: "Serie Ejemplo", episode_numbers: []} =
             EpisodeSuggestion.from_path("Serie Ejemplo/Season 1/05.mkv")

    assert %{title: "Serie Ejemplo", episode_numbers: []} =
             EpisodeSuggestion.from_path("Serie Ejemplo.mkv")

    assert EpisodeSuggestion.from_path("0001.mkv") == nil
    assert EpisodeSuggestion.from_path(<<255>>) == nil
  end
end
