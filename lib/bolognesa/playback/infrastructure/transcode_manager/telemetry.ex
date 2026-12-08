defmodule Bolognesa.Playback.Infrastructure.TranscodeManager.Telemetry do
  @moduledoc "Emit Playback telemetry for transcode sessions and the encoder boot probe."
  alias Bolognesa.Infrastructure.Observability.PlaybackEvents
  alias Bolognesa.Playback.Domain.ReadModels.TranscodeSession

  @type event :: :started | :preparation | :paced | :exited | :closed

  @spec emit(event(), TranscodeSession.t(), map(), map()) :: :ok
  def emit(event, session, measurements, metadata) do
    fields =
      %{
        session_id: session.id,
        file_id: session.file_id,
        strategy: session.plan.mode,
        transport: session.plan.transport
      }
      |> Map.merge(metadata)
      |> PlaybackEvents.sanitize_delivery_metadata()

    :telemetry.execute([:bolognesa, :playback, :session, event], measurements, fields)
  end

  @doc "Report the boot probe of a hardware video encoder; anything but `:ready` falls back."
  @spec emit_probe(atom(), atom(), non_neg_integer()) :: :ok
  def emit_probe(encoder, result, duration_ms) do
    :telemetry.execute(
      [:bolognesa, :playback, :encoder, :probed],
      %{count: 1, duration_ms: duration_ms},
      %{encoder: encoder, result: result}
    )
  end
end
