defmodule BolognesaWeb.AlbumDownloadController.EntryNamesTest do
  use ExUnit.Case, async: true

  alias BolognesaWeb.AlbumDownloadController.EntryNames

  defp entry(title, track_number, position \\ 1) do
    %{
      track: %{title: title, track_number: track_number},
      position: position,
      extension: ".mp3"
    }
  end

  defp names(entries), do: entries |> EntryNames.put_names() |> Enum.map(& &1.name)

  test "numbers by track number, or by album position without one" do
    assert names([entry("One", 7), entry("Two", nil, 2)]) == ["07 - One.mp3", "02 - Two.mp3"]
  end

  test "replaces path separators and control characters" do
    assert names([entry("a/b\\c\nd\0e", 1)]) == ["01 - a_b_c_d_e.mp3"]
  end

  test "cuts a title to 180 bytes without splitting a character" do
    title = "a" <> String.duplicate("á", 100)

    assert names([entry(title, 1)]) == ["01 - a" <> String.duplicate("á", 89) <> ".mp3"]
  end

  test "numbers names that differ only in case" do
    assert names([entry("Song", 1), entry("SONG", 1), entry("song", 1)]) ==
             ["01 - Song.mp3", "01 - SONG (2).mp3", "01 - song (3).mp3"]
  end
end
