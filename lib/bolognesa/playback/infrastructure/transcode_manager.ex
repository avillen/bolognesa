defmodule Bolognesa.Playback.Infrastructure.TranscodeManager do
  @moduledoc "Supervise one process per transcode session, up to a concurrent session limit."
  alias Bolognesa.Playback.Domain.Policies.Negotiation
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ReadModels.TranscodeSession
  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef
  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan
  alias Bolognesa.Playback.Infrastructure.LocalMediaFile
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegArgs
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegProcess
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.SessionServer
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.Storage
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.VideoEncoder
  alias Ecto.UUID
  use Supervisor

  @registry __MODULE__.Registry
  @sessions __MODULE__.Sessions
  @admission __MODULE__.Admission
  # Matches the session's shutdown: FFmpeg's grace period, the kill and the directory removal.
  @stop_timeout 10_000
  @admit_timeout 15_000

  @type stop_reason :: TranscodeSession.stop_reason()

  @type failure ::
          LocalMediaFile.failure()
          | :busy
          | :tool_unavailable
          | :unsafe_root
          | :storage_unavailable

  @doc "Options: `max_sessions`, the concurrent session limit (defaults to the configured one)."
  @spec start_link(keyword()) :: Supervisor.on_start() | {:error, Storage.failure()}
  def start_link(opts) do
    with {:ok, root} <- Storage.root() do
      Storage.remove_abandoned(root)
      Supervisor.start_link(__MODULE__, opts, name: __MODULE__)
    end
  end

  @spec start(
          pos_integer(),
          ContentRef.t(),
          pos_integer(),
          Source.t(),
          DeliveryPlan.t(),
          integer(),
          stop_reason() | :session_replaced
        ) :: {:ok, TranscodeSession.t()} | {:error, failure()}
  # The caller (LocalDeliveryExecutor) passes a plan already validated against the source.
  def start(
        actor_id,
        content_ref,
        file_id,
        source,
        %DeliveryPlan{} = strategy,
        offset_ms,
        replace_reason \\ :session_replaced
      ) do
    request = %{
      actor_id: actor_id,
      content_ref: content_ref,
      file_id: file_id,
      source: source,
      strategy: strategy,
      offset_ms: offset_ms
    }

    requested_at = System.monotonic_time(:millisecond)

    with {:ok, session, executable, args} <- prepare_session(request) do
      launch = %{
        session: session,
        executable: executable,
        args: args,
        owner: self(),
        registry: @registry,
        requested_at: requested_at
      }

      # Serialized so another actor cannot take the slot freed by replacing an own session.
      Agent.get(@admission, fn _ -> admit(actor_id, replace_reason, launch) end, @admit_timeout)
    end
  end

  @spec lookup(String.t()) :: {:ok, TranscodeSession.t()} | {:error, :not_found}
  def lookup(id), do: call(id, :lookup, {:error, :not_found})

  @spec status(String.t()) :: :ready | :waiting | :not_found
  def status(id), do: call(id, :status, :not_found)

  @doc "Renew the session's activity; a requested segment number also drives production."
  @spec touch(String.t(), non_neg_integer() | nil) :: :ok | {:error, :not_found}
  def touch(id, segment \\ nil), do: call(id, {:touch, segment}, {:error, :not_found})

  @spec stop(String.t(), stop_reason()) :: :ok
  def stop(id, reason \\ :operator_stop)
      when reason in [
             :operator_stop,
             :version_selected,
             :seek,
             :ended,
             :client_error,
             :preparation_timeout,
             :source_invalidated,
             :liveview_terminated
           ],
      do: stop_registered({:id, id}, reason)

  @spec stop_all() :: :ok
  def stop_all do
    for {_, pid, _, _} <- DynamicSupervisor.which_children(@sessions),
        is_pid(pid),
        do: stop_session(pid, :operator_stop)

    :ok
  end

  @spec stop_by_actor(pos_integer()) :: :ok
  def stop_by_actor(actor_id), do: stop_actor(actor_id, :logout)

  @doc "H.264 profile of converted video with the encoder resolved at boot."
  @spec h264_profile() :: Negotiation.h264_profile()
  def h264_profile, do: VideoEncoder.h264_profile(VideoEncoder.effective())

  @impl true
  def init(opts) do
    VideoEncoder.resolve()

    # Each session is one FFmpeg producer; suspended sessions still hold a slot.
    max_sessions =
      Keyword.get_lazy(opts, :max_sessions, fn ->
        Application.get_env(:bolognesa, :transcode_max_sessions, 1)
      end)

    children = [
      {Registry, keys: :unique, name: @registry},
      {DynamicSupervisor, name: @sessions, strategy: :one_for_one, max_children: max_sessions},
      %{id: @admission, start: {Agent, :start_link, [fn -> nil end, [name: @admission]]}}
    ]

    Supervisor.init(children, strategy: :rest_for_one)
  end

  defp admit(actor_id, replace_reason, launch) do
    stop_actor(actor_id, replace_reason)
    child = {SessionServer, {via(launch.session.id), launch}}

    case DynamicSupervisor.start_child(@sessions, child) do
      {:ok, _pid} -> {:ok, launch.session}
      {:error, :max_children} -> {:error, :busy}
      {:error, reason} -> {:error, reason}
    end
  end

  defp via(id), do: {:via, Registry, {@registry, {:id, id}}}

  defp call(id, message, missing) do
    GenServer.call(via(id), message)
  catch
    # The session ended between lookup and call, or was never registered.
    :exit, _ -> missing
  end

  defp stop_actor(actor_id, reason), do: stop_registered({:actor, actor_id}, reason)

  defp stop_registered(key, reason) do
    case Registry.lookup(@registry, key) do
      [{pid, _}] -> stop_session(pid, reason)
      [] -> :ok
    end
  end

  # gen_server runs terminate/2 before replying to a {:stop, _, reply, _} result, so the call
  # returns once the session has cleaned up. terminate_child then removes the child from the
  # supervisor synchronously (or kills it after its shutdown), so the slot is free on return.
  defp stop_session(pid, reason) do
    try do
      GenServer.call(pid, {:stop, reason}, @stop_timeout)
    catch
      :exit, _ -> :ok
    end

    DynamicSupervisor.terminate_child(@sessions, pid)
    :ok
  end

  defp prepare_session(request) do
    source = request.source

    with {:ok, root} <- Storage.root(),
         {:ok, executable} <- FfmpegProcess.executable(),
         :ok <- LocalMediaFile.validate(source) do
      id = UUID.generate()
      directory = Storage.session_directory(root, id)

      session = %TranscodeSession{
        id: id,
        actor_id: request.actor_id,
        content_ref: request.content_ref,
        file_id: request.file_id,
        revision: source.revision,
        offset_ms: request.offset_ms,
        duration_ms: source.duration_ms,
        directory: directory,
        plan: request.strategy
      }

      args =
        FfmpegArgs.for(
          session.plan,
          Path.join(source.path, source.relative_path),
          directory,
          session.offset_ms,
          threads: Application.get_env(:bolognesa, :transcode_threads, 2),
          encoder: VideoEncoder.effective()
        )

      {:ok, session, executable, args}
    end
  end
end
