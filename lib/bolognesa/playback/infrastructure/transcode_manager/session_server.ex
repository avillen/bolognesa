defmodule Bolognesa.Playback.Infrastructure.TranscodeManager.SessionServer do
  @moduledoc "Own one session's FFmpeg process and its private sliding HLS directory."
  alias Bolognesa.Infrastructure.Observability
  alias Bolognesa.Playback.Domain.ReadModels.TranscodeSession
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegProcess
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.HlsPlaylist
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.Preparation
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.Storage
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.Telemetry
  use GenServer, restart: :temporary, shutdown: 10_000

  @idle_ms 300_000
  @tick_ms 5_000

  # Production follows the browser's segment requests. Both bounds stay below the
  # 12-segment playlist window, so no unrequested segment is deleted.
  @stop_ahead 8
  @continue_ahead 5

  @type launch :: %{
          session: TranscodeSession.t(),
          executable: Path.t(),
          args: [String.t()],
          owner: pid(),
          registry: Registry.registry(),
          requested_at: integer()
        }

  @spec start_link({GenServer.name(), launch()}) :: GenServer.on_start()
  def start_link({name, launch}), do: GenServer.start_link(__MODULE__, launch, name: name)

  @impl true
  def init(launch) do
    # A suspended FFmpeg never gets SIGPIPE, so terminate/2 must run on shutdown.
    Process.flag(:trap_exit, true)
    session = launch.session

    with :ok <- register_actor(launch.registry, session.actor_id, session.file_id),
         :ok <- Storage.create_session_directory(session.directory) do
      launch_session(launch)
    else
      {:error, reason} -> {:stop, reason}
    end
  end

  @impl true
  def handle_call(:lookup, _from, state), do: {:reply, {:ok, state.session}, state}

  def handle_call(:status, _from, state) do
    {status, count, published_ms} = HlsPlaylist.read(state.session.directory)
    preparation = Preparation.observe(state.preparation, status, count, published_ms)
    {:reply, status, %{state | preparation: preparation}}
  end

  def handle_call({:touch, segment}, _from, state) do
    requested = max(state.requested, segment || -1)

    case regulate(%{state | last_activity: now(), requested: requested}) do
      {:ok, state} -> {:reply, :ok, state}
      {:close, reason, state} -> {:stop, closing(reason), {:error, :not_found}, state}
    end
  end

  def handle_call({:stop, reason}, _from, state), do: {:stop, closing(reason), :ok, state}

  @impl true
  def handle_info({port, {:exit_status, status}}, %{port: port} = state) do
    session = state.session
    result = if status == 0, do: :finished, else: :failed
    Telemetry.emit(:exited, session, %{count: 1, exit_status: status}, %{reason: result})
    state = %{state | port: nil, suspended?: false}

    if status == 0 do
      {:noreply, %{state | session: %{session | status: result}}}
    else
      {:stop, closing(:ffmpeg_failed), state}
    end
  end

  def handle_info({port, {:data, line}}, %{port: port} = state) do
    state = %{state | preparation: Preparation.consume(state.preparation, line)}
    noreply(regulate(state))
  end

  def handle_info({:DOWN, ref, :process, _owner, reason}, %{owner_ref: ref} = state) do
    metadata = %{termination_reason: Observability.exit_reason(reason)}
    {:stop, closing(:owner_terminated, metadata), state}
  end

  def handle_info(:tick, state) do
    Process.send_after(self(), :tick, @tick_ms)
    noreply(enforce_limits(state))
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl true
  def terminate({:shutdown, {:closed, reason, metadata}}, state),
    do: close(state, reason, metadata)

  def terminate(_reason, state), do: close(state, :shutdown, %{})

  # A unique key makes concurrent starts for one actor fail atomically. The value is the
  # session's file, so open sessions can be found by file.
  defp register_actor(registry, actor_id, file_id) do
    case Registry.register(registry, {:actor, actor_id}, file_id) do
      {:ok, _owner} -> :ok
      {:error, {:already_registered, _pid}} -> {:error, :busy}
    end
  end

  defp launch_session(launch) do
    session = launch.session
    spawn_started = now()

    case FfmpegProcess.open(launch.executable, launch.args) do
      {:ok, port} ->
        started_at = now()

        Telemetry.emit(
          :started,
          session,
          %{
            count: 1,
            prelaunch_ms: spawn_started - launch.requested_at,
            spawn_ms: started_at - spawn_started
          },
          %{offset_ms: session.offset_ms}
        )

        Process.send_after(self(), :tick, @tick_ms)

        {:ok,
         %{
           session: session,
           port: port,
           owner_ref: Process.monitor(launch.owner),
           last_activity: started_at,
           started_at: started_at,
           suspended?: false,
           suspended_at: nil,
           requested: -1,
           preparation: Preparation.new(session, started_at)
         }}

      {:error, reason} ->
        File.rm_rf(session.directory)
        {:stop, reason}
    end
  end

  defp noreply({:ok, state}), do: {:noreply, state}
  defp noreply({:close, reason, state}), do: {:stop, closing(reason), state}

  defp closing(reason, metadata \\ %{}), do: {:shutdown, {:closed, reason, metadata}}

  defp enforce_limits(state) do
    cond do
      now() - state.last_activity > @idle_ms -> {:close, :idle_timeout, state}
      Storage.over_limit?(state.session.directory) -> {:close, :storage_limit, state}
      true -> regulate(state)
    end
  end

  defp regulate(%{port: nil} = state), do: {:ok, state}

  defp regulate(state) do
    ahead = HlsPlaylist.last_segment(state.session.directory) - state.requested

    cond do
      not state.suspended? and ahead >= @stop_ahead -> signal(state, :suspend)
      state.suspended? and ahead <= @continue_ahead -> signal(state, :resume)
      true -> {:ok, state}
    end
  end

  defp signal(state, action) do
    case FfmpegProcess.signal(state.port, action) do
      :ok -> {:ok, paced(state, action, now())}
      _ -> {:close, :process_missing, state}
    end
  end

  defp paced(state, :suspend, at) do
    Telemetry.emit(:paced, state.session, %{count: 1}, %{action: :suspend})
    %{state | suspended?: true, suspended_at: at}
  end

  defp paced(state, :resume, at) do
    measurements = %{count: 1, duration_ms: at - state.suspended_at}
    Telemetry.emit(:paced, state.session, measurements, %{action: :resume})
    %{state | suspended?: false, suspended_at: nil}
  end

  defp close(state, reason, metadata) do
    if reason == :preparation_timeout, do: Preparation.timed_out(state.preparation)

    FfmpegProcess.close(state.port, state.suspended?)
    File.rm_rf(state.session.directory)

    Telemetry.emit(
      :closed,
      state.session,
      %{count: 1, duration_ms: now() - state.started_at},
      Map.put(metadata, :reason, reason)
    )
  end

  defp now, do: System.monotonic_time(:millisecond)
end
