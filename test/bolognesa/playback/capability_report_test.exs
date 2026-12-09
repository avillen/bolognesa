defmodule Bolognesa.Playback.CapabilityReportTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Playback.Domain.ValueObjects.CapabilityReport
  alias Bolognesa.Playback.Domain.ValueObjects.PlaybackCandidate

  @candidates [
    %PlaybackCandidate{id: "c0", plan: nil, transports: [:file]},
    %PlaybackCandidate{id: "c1", plan: nil, transports: [:hls_js, :native_hls]}
  ]

  defp observation(overrides \\ %{}) do
    Map.merge(
      %{"candidate_id" => "c0", "transport" => "file", "support" => "supported"},
      overrides
    )
  end

  defp report(overrides \\ %{}) do
    Map.merge(
      %{
        "version" => 1,
        "generation" => "generation",
        "preference" => "auto",
        "results" => [observation()]
      },
      overrides
    )
  end

  defp parse(raw), do: CapabilityReport.new(raw, @candidates, "generation")

  test "a closed report becomes bounded observations keyed by candidate" do
    raw =
      report(%{
        "preference" => "compatible",
        "results" => [
          observation(%{"smooth" => "no"}),
          observation(%{"candidate_id" => "c1", "transport" => "hls_js", "support" => "unknown"})
        ]
      })

    assert {:ok, %CapabilityReport{preference: :compatible, results: results}} = parse(raw)

    assert results["c0"] == %{transport: :file, support: :supported, smooth: :no}

    assert %{transport: :hls_js, support: :unknown, smooth: :unknown} = results["c1"]
  end

  test "anything outside the closed shape is rejected" do
    invalid = [
      "not a map",
      report(%{"extra" => "key"}),
      Map.delete(report(), "preference"),
      report(%{"version" => 2}),
      report(%{"generation" => "other"}),
      report(%{"generation" => ""}),
      report(%{"preference" => "fastest"}),
      report(%{"results" => "none"}),
      report(%{"results" => List.duplicate(observation(), 7)}),
      report(%{"results" => [observation(%{"extra" => "key"})]}),
      report(%{"results" => [observation(%{"support" => "probably"})]}),
      report(%{"results" => [observation(%{"smooth" => "maybe"})]}),
      report(%{"results" => ["c0"]})
    ]

    for raw <- invalid do
      assert {:error, :invalid_report} = parse(raw), "expected #{inspect(raw)} to be invalid"
    end
  end

  test "the retired power efficiency field is still accepted when valid but not kept" do
    raw = report(%{"results" => [observation(%{"power_efficient" => "yes"})]})
    assert {:ok, %CapabilityReport{results: %{"c0" => observation}}} = parse(raw)
    refute Map.has_key?(observation, :power_efficient)

    raw = report(%{"results" => [observation(%{"power_efficient" => "efficient"})]})
    assert {:error, :invalid_report} = parse(raw)
  end

  test "an observation must name an issued candidate with one of its transports" do
    for result <- [
          observation(%{"candidate_id" => "c9"}),
          observation(%{"transport" => "hls_js"}),
          observation(%{"candidate_id" => "c1", "transport" => "file"}),
          observation(%{"transport" => "carrier_pigeon"})
        ] do
      assert {:error, :invalid_report} = parse(report(%{"results" => [result]}))
    end
  end

  test "a candidate cannot be observed twice" do
    results = [observation(), observation(%{"support" => "unsupported"})]
    assert {:error, :invalid_report} = parse(report(%{"results" => results}))
  end
end
