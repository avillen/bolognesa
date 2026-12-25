defmodule Bolognesa.Movies.TitleHintTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Movies.Domain.ValueObjects.TitleHint

  test "extracts title and year from a release name without directories" do
    assert {:ok, %{title: "Mi pelicula", year: 2001}} =
             TitleHint.from_path("privado/carpeta/Mi.pelicula.(2001).1080p.mkv")

    assert {:ok, %{title: "Otra película", year: nil}} =
             TitleHint.from_path("películas/Otra_película.mp4")
  end

  test "rejects invalid UTF-8 and names without a title" do
    assert {:error, :unusable_name} = TitleHint.from_path(<<"privado/pelicula-", 255, ".mkv">>)
    assert {:error, :unusable_name} = TitleHint.from_path("carpeta/1080p.BluRay.mkv")
    assert {:error, :unusable_name} = TitleHint.from_path("private/1080p.WEB-DL.x265.mkv")
    assert {:error, :unusable_name} = TitleHint.from_path("carpeta/.mp4")
  end

  test "the last year is the release year, earlier ones belong to the title" do
    for {name, title, year} <- [
          {"Blade.Runner.2049.2017.1080p.mkv", "Blade Runner 2049", 2017},
          {"Wonder Woman 1984 (2020).mkv", "Wonder Woman 1984", 2020},
          {"2001 A Space Odyssey (1968).mkv", "2001 A Space Odyssey", 1968},
          {"Heat (1995) [Remastered 2022].mkv", "Heat", 1995},
          {"Metropolis (1927) (2010 Restoration).mkv", "Metropolis", 1927}
        ] do
      assert {:ok, %{title: ^title, year: ^year}} = TitleHint.from_path(name)
    end
  end
end
