defmodule Bolognesa.Series.SeriesMatchTest do
  use ExUnit.Case, async: true
  alias Bolognesa.Series.Domain.Policies.SeriesMatch
  alias Bolognesa.Series.Domain.ValueObjects.EpisodeHint
  alias Bolognesa.Series.Domain.ValueObjects.SeriesCandidate

  test "non-Latin titles are compared by their letters" do
    candidate = %SeriesCandidate{provider_id: 1, title: "進撃の巨人", year: nil}
    other = %SeriesCandidate{provider_id: 2, title: "鬼滅の刃", year: nil}

    assert {:ok, ^candidate} = SeriesMatch.select(hint("進撃の巨人"), [candidate, other])
    assert {:error, :no_match} = SeriesMatch.select(hint("呪術廻戦"), [candidate, other])
  end

  test "accents and punctuation are ignored" do
    candidate = %SeriesCandidate{provider_id: 1, title: "elan show", year: nil}

    assert {:ok, ^candidate} = SeriesMatch.select(hint("Élan: Show"), [candidate])
  end

  defp hint(title), do: %EpisodeHint{title: title}
end
