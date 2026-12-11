defmodule BolognesaWeb.Music.Index.Components.ArtworkTest do
  use ExUnit.Case, async: true
  alias BolognesaWeb.Music.Index.Components.Artwork

  test "initials come from the first two words and ignore punctuation" do
    assert Artwork.initials(~s("The Beatles 1")) == "TB"
    assert Artwork.initials("AC/DC") == "AD"
    assert Artwork.initials("ACDC") == "A"
    assert Artwork.initials("Aerosmith") == "A"
    assert Artwork.initials("Alarma!!") == "A"
    assert Artwork.initials("Jean-Michel Jarre") == "JM"
    assert Artwork.initials("ñandú 2000") == "Ñ2"
  end

  test "a title without letters or digits, or without a title, has no initials" do
    assert Artwork.initials("!!!") == ""
    assert Artwork.initials(nil) == ""
  end
end
