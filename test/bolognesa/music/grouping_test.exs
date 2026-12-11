defmodule Bolognesa.Music.GroupingTest do
  use ExUnit.Case, async: true
  alias Bolognesa.Music.Domain.Policies.Grouping
  alias Bolognesa.Music.Domain.ValueObjects.CatalogMetadata
  alias Bolognesa.Music.Domain.ValueObjects.FileTags
  alias Bolognesa.Music.Domain.ValueObjects.Observation

  test "folder and library boundaries separate otherwise identical albums" do
    first = Grouping.album_key(1, "a", " Sample Album ", nil)
    assert first == Grouping.album_key(1, "a", "sample album", nil)
    refute first == Grouping.album_key(1, "b", "sample album", nil)
    refute first == Grouping.album_key(2, "a", "sample album", nil)
    assert nil == Grouping.album_key(1, "a", nil, "Sample Artist")
    assert Grouping.artist_key("  Élan!  ") == "élan!"
    assert Grouping.artist_key("Straße") == Grouping.artist_key("STRASSE")
  end

  test "compilation credit, numbers and ungrouped filename fallback" do
    observation = %Observation{
      library_id: 1,
      relative_path: "album/song.mp3",
      music_tags: %FileTags{
        artist: "Solo",
        album_artist: "Ensemble",
        album: "Compilation",
        disc_number: 2,
        track_number: 3
      }
    }

    metadata = CatalogMetadata.from_observation(observation)
    assert metadata.title == "song"
    assert metadata.artist == "Solo"
    assert metadata.album_artist == "Ensemble"
    assert metadata.source_parent == "album"
    assert metadata.disc_number == 2
    assert metadata.track_number == 3

    fallback =
      CatalogMetadata.from_observation(%{
        observation
        | relative_path: <<"song-", 255, ".mp3">>,
          music_tags: %FileTags{}
      })

    assert String.valid?(fallback.title)
    assert fallback.album == nil
    assert fallback.artist == nil
  end

  describe "disc folders" do
    defp meta(path, tags \\ %{}) do
      CatalogMetadata.from_observation(%Observation{
        library_id: 1,
        relative_path: path,
        music_tags: struct(FileTags, Map.merge(%{album: "Album"}, tags))
      })
    end

    test "accepted forms fold into the grandparent and give the disc number" do
      for {folder, disc} <- [
            {"CD1", 1},
            {"cd 2", 2},
            {"CD-3", 3},
            {"CD_4", 4},
            {"Disc 2", 2},
            {"Disk 12", 12},
            {"Disco 2", 2},
            {"[CD1]", 1},
            {"(Disc 2)", 2}
          ] do
        result = meta("Artist/Album/#{folder}/song.mp3")
        assert result.source_parent == "Artist/Album", folder
        assert result.disc_number == disc, folder
      end
    end

    test "look-alikes keep their own parent" do
      for folder <- ["Bonus CD", "CD", "1995.Album (Disc 1)", "CD123", "CD0", "[CD1)"] do
        result = meta("Artist/Album/#{folder}/song.mp3")
        assert result.source_parent == "Artist/Album/#{folder}", folder
        assert result.disc_number == nil, folder
      end
    end

    test "a disc tag wins over the folder number" do
      assert meta("Artist/Album/CD1/song.mp3", %{disc_number: 2}).disc_number == 2
    end

    test "a disc folder at the library root is unchanged" do
      result = meta("CD1/song.mp3")
      assert result.source_parent == "CD1"
      assert result.disc_number == nil
    end

    test "invalid UTF-8 in the path does not crash" do
      assert meta(<<"Artist/", 255, "/CD1/song.mp3">>).source_parent == <<"Artist/", 255>>
      assert meta(<<"Artist/Album/CD", 255, "/song.mp3">>).disc_number == nil
    end
  end
end
