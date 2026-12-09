defmodule Bolognesa.Libraries.InspectionDomainTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Libraries.Domain.ValueObjects.Inspection.TechnicalMedia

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
