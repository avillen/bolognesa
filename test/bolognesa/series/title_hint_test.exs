defmodule Bolognesa.Series.TitleHintTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Series.Domain.ValueObjects.TitleHint

  test "a bare title keeps every word, including dotted ones" do
    assert {:ok, %{title: "Mr Robot", year: 2015}} = TitleHint.from_title("Mr.Robot (2015)")
    assert {:ok, %{title: "Serie", year: nil}} = TitleHint.from_title("Serie.1080p")
  end

  test "a bare title rejects invalid UTF-8 and names without a title" do
    assert {:error, :unusable_name} = TitleHint.from_title(<<"serie-", 255>>)
    assert {:error, :unusable_name} = TitleHint.from_title("1080p.WEB-DL")
  end

  test "the last year is the release year, earlier ones belong to the title" do
    assert {:ok, %{title: "Class of 1999", year: 2024}} =
             TitleHint.from_title("Class of 1999 (2024)")

    assert {:ok, %{title: "Serie", year: 1995}} =
             TitleHint.from_title("Serie (1995) [Remastered 2022]")
  end
end
