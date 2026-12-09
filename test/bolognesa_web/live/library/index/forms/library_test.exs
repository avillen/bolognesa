defmodule BolognesaWeb.Library.Index.Forms.LibraryTest do
  use ExUnit.Case, async: true

  alias BolognesaWeb.Library.Index.Forms.Library

  test "limits the name by bytes, as the library domain does" do
    assert Library.changeset(%{name: String.duplicate("a", 120), path: "/media"}).valid?
    refute Library.changeset(%{name: String.duplicate("a", 121), path: "/media"}).valid?

    # 100 characters but 200 bytes: the domain would reject it as an invalid name.
    changeset = Library.changeset(%{name: String.duplicate("é", 100), path: "/media"})
    refute changeset.valid?
    assert Keyword.has_key?(changeset.errors, :name)
  end

  test "limits the path by bytes and requires it to be absolute" do
    refute Library.changeset(%{name: "Films", path: "/" <> String.duplicate("é", 2048)}).valid?
    refute Library.changeset(%{name: "Films", path: "media"}).valid?
    assert Library.changeset(%{name: "Films", path: "/media"}).valid?
  end
end
