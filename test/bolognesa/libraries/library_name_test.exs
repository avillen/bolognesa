defmodule Bolognesa.Libraries.LibraryNameTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Libraries.Domain.ValueObjects.Files.LibraryName

  test "trims the name" do
    assert {:ok, "Films"} = LibraryName.new("  Films  ")
  end

  test "limits the trimmed name to 120 bytes" do
    name = String.duplicate("é", 60)
    assert {:ok, ^name} = LibraryName.new(" #{name} ")
    assert {:error, :invalid_name} = LibraryName.new(name <> "a")
  end

  test "rejects a blank, non UTF-8 or non text name" do
    for name <- [" ", <<255>>, nil] do
      assert {:error, :invalid_name} = LibraryName.new(name)
    end
  end
end
