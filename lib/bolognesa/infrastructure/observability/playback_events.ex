defmodule Bolognesa.Infrastructure.Observability.PlaybackEvents do
  @moduledoc "Fixed Playback event names and their validated emitter."

  @events [
    [:bolognesa, :playback, :session, :started],
    [:bolognesa, :playback, :session, :closed],
    [:bolognesa, :playback, :session, :exited],
    [:bolognesa, :playback, :session, :preparation],
    [:bolognesa, :playback, :session, :paced],
    [:bolognesa, :playback, :liveview, :terminated],
    [:bolognesa, :playback, :hls, :failed],
    [:bolognesa, :playback, :browser, :diagnostic]
  ]

  @delivery_enums %{
    strategy: [
      :direct,
      :remux,
      :audio_conversion,
      :video_conversion,
      :full_conversion,
      :audio_only,
      :full_transcode
    ],
    transport: [:file, :native_hls, :hls_js]
  }

  @spec sanitize_delivery_metadata(map()) :: map()
  def sanitize_delivery_metadata(metadata) do
    Enum.reduce(@delivery_enums, metadata, fn {key, allowed}, acc ->
      if Map.get(acc, key) in allowed, do: acc, else: Map.delete(acc, key)
    end)
  end

  @doc """
  Emit a fixed Playback event. Names outside the allowlist are dropped, only numeric
  measurements are kept and delivery metadata is limited to known values, so no emitter
  can put untrusted or unbounded values into the shared subscriber and metrics.
  """
  @spec emit([atom()], map(), map()) :: :ok
  def emit(event, measurements, metadata) when event in @events do
    numeric = Map.filter(measurements, fn {_name, value} -> is_number(value) end)
    :telemetry.execute(event, numeric, sanitize_delivery_metadata(metadata))
  end

  def emit(_event, _measurements, _metadata), do: :ok

  @spec events() :: [[atom()]]
  def events, do: @events
end
