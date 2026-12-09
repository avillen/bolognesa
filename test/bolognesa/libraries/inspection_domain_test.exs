defmodule Bolognesa.Libraries.InspectionDomainTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Libraries.Domain.Entities.Inspection
  alias Bolognesa.Libraries.Domain.ValueObjects.Inspection.TechnicalMedia

  test "limits refreshing a finished inspection to once every thirty seconds" do
    now = ~U[2026-10-05 00:01:00Z]

    assert Inspection.refresh_limited?(:succeeded, DateTime.add(now, -29, :second), now)
    assert Inspection.refresh_limited?(:failed, now, now)
    refute Inspection.refresh_limited?(:succeeded, DateTime.add(now, -30, :second), now)
    refute Inspection.refresh_limited?(:pending, now, now)
    refute Inspection.refresh_limited?(:running, now, now)
  end

  test "normalizes bounded technical data and rejects invalid values" do
    attrs = %{
      format: "matroska",
      duration_ms: 2_500,
      tracks: [
        %{kind: :video, codec: "h264", width: 1920, height: 1080},
        %{kind: :audio, codec: "aac", channels: 2, language: "es"}
      ]
    }

    assert {:ok, media} = TechnicalMedia.new(attrs)
    assert media.duration_ms == 2_500
    assert Enum.map(media.tracks, & &1.kind) == [:video, :audio]
    assert {:error, :invalid_data} = TechnicalMedia.new(%{attrs | duration_ms: -1})

    assert {:error, :invalid_data} =
             TechnicalMedia.new(%{attrs | tracks: [%{kind: :video, codec: ""}]})

    assert {:error, :invalid_data} =
             TechnicalMedia.new(%{attrs | tracks: List.duplicate(hd(attrs.tracks), 129)})
  end
end
