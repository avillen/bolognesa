defmodule Bolognesa.Movies.IdentificationPolicyTest do
  use ExUnit.Case, async: true
  alias Bolognesa.Movies.Domain.Policies.IdentificationPolicy

  test "transient errors stop retrying on the twelfth attempt" do
    assert IdentificationPolicy.max_attempts() == 12

    for reason <- [:rate_limited, :provider_unavailable] do
      assert {:retry, ^reason} = IdentificationPolicy.failure_action(reason, 1)
      assert {:retry, ^reason} = IdentificationPolicy.failure_action(reason, 11)
      assert {:fail, ^reason} = IdentificationPolicy.failure_action(reason, 12)
    end

    assert {:fail, :not_configured} = IdentificationPolicy.failure_action(:not_configured, 1)
  end

  test "matching ignores accents and punctuation but requires compatible known years" do
    hint = %{title: "Élan: Film", year: 2001}

    candidate = %Bolognesa.Movies.Domain.ValueObjects.MovieCandidate{
      provider_id: 1,
      title: "elan film",
      year: 2001
    }

    refute IdentificationPolicy.needs_review?(hint, candidate)
    refute IdentificationPolicy.needs_review?(hint, %{candidate | year: nil})
    assert IdentificationPolicy.needs_review?(hint, %{candidate | year: 2002})
    assert IdentificationPolicy.needs_review?(hint, %{candidate | title: "Another"})
  end

  test "non-Latin titles are compared by their letters" do
    hint = %{title: "千と千尋の神隠し", year: nil}

    candidate = %Bolognesa.Movies.Domain.ValueObjects.MovieCandidate{
      provider_id: 1,
      title: "千と千尋の神隠し",
      year: nil
    }

    refute IdentificationPolicy.needs_review?(hint, candidate)
    assert IdentificationPolicy.needs_review?(hint, %{candidate | title: "となりのトトロ"})
  end
end
