defmodule BolognesaWeb.Music.Index.PathsTest do
  use ExUnit.Case, async: true
  alias BolognesaWeb.Music.Index.Paths

  defp query(path) do
    assert String.starts_with?(path, "/music?")
    path |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
  end

  test "an artist opens its albums within the library" do
    assert query(Paths.artist(%{library_id: 3}, 7)) ==
             %{"library_id" => "3", "view" => "albums", "artist_id" => "7"}
  end

  test "an album keeps the artist it was reached from" do
    params = %{library_id: 3, view: :albums, artist_id: 7}

    assert query(Paths.album(params, 9)) ==
             %{"library_id" => "3", "view" => "album", "artist_id" => "7", "album_id" => "9"}
  end

  test "albums are the artist's when one is given and the library's otherwise" do
    assert query(Paths.albums(%{library_id: 3}, nil)) ==
             %{"library_id" => "3", "view" => "albums"}

    assert query(Paths.albums(%{library_id: 3}, 7)) ==
             %{"library_id" => "3", "view" => "albums", "artist_id" => "7"}
  end

  test "search and pages keep the browse parameters" do
    browse = %{library_id: 3, view: :tracks}

    assert query(Paths.search(browse, "blue")) ==
             %{"library_id" => "3", "view" => "tracks", "query" => "blue"}

    assert query(Paths.page(browse, "blue", 2)) ==
             %{"library_id" => "3", "view" => "tracks", "query" => "blue", "page" => "2"}
  end
end
