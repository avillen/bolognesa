defmodule Bolognesa.Infrastructure.Observability.PlaybackEventsTest do
  use ExUnit.Case, async: true

  alias Bolognesa.Infrastructure.Observability.PlaybackEvents

  @event [:bolognesa, :playback, :hls, :failed]

  setup do
    handler = {__MODULE__, make_ref()}
    parent = self()

    :ok =
      :telemetry.attach(
        handler,
        @event,
        fn event, measurements, metadata, _config ->
          send(parent, {:emitted, event, measurements, metadata})
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  test "emits a fixed playback event with numeric measurements and known delivery values" do
    assert :ok =
             PlaybackEvents.emit(
               @event,
               %{count: 1, label: "not numeric"},
               %{strategy: :remux, transport: :hls_js, status: 404}
             )

    assert_receive {:emitted, @event, %{count: 1} = measurements,
                    %{strategy: :remux, transport: :hls_js, status: 404}}

    assert measurements == %{count: 1}
  end

  test "drops delivery values outside the known sets" do
    PlaybackEvents.emit(@event, %{count: 1}, %{strategy: :secret, transport: "udp", status: 404})

    assert_receive {:emitted, @event, _measurements, metadata}
    refute Map.has_key?(metadata, :strategy)
    refute Map.has_key?(metadata, :transport)
    assert metadata.status == 404
  end

  test "ignores an event name that is not part of the playback contract" do
    assert :ok = PlaybackEvents.emit([:bolognesa, :playback, :other, :failed], %{count: 1}, %{})
    refute_receive {:emitted, _, _, _}, 50
  end
end
