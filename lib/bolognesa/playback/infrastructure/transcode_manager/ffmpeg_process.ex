defmodule Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegProcess do
  @moduledoc "Start the FFmpeg OS process behind a port and control it with POSIX signals."

  @kill_after_ms 5_000
  @killed_wait_ms 2_000

  @type action :: :suspend | :resume

  @spec executable() :: {:ok, Path.t()} | {:error, :tool_unavailable}
  def executable do
    case System.find_executable(Application.get_env(:bolognesa, :ffmpeg_executable) || "ffmpeg") do
      nil -> {:error, :tool_unavailable}
      executable -> {:ok, executable}
    end
  end

  @spec open(Path.t(), [String.t()]) :: {:ok, port()} | {:error, :tool_unavailable}
  def open(executable, args) do
    {:ok,
     Port.open({:spawn_executable, executable}, [
       :binary,
       {:line, 1024},
       :exit_status,
       :stderr_to_stdout,
       args: args
     ])}
  rescue
    ArgumentError -> {:error, :tool_unavailable}
    ErlangError -> {:error, :tool_unavailable}
  end

  @spec signal(port(), action()) :: :ok | {:error, :process_missing}
  def signal(port, :suspend), do: kill(os_pid(port), "STOP")
  def signal(port, :resume), do: kill(os_pid(port), "CONT")

  @doc """
  Stop the process and wait for it to exit, killing it if it outlives the grace period.
  A stopped process cannot handle TERM, so a suspended one is continued first.
  Only the port's owner receives its exit status, so the owner must call this.
  """
  @spec close(port() | nil, boolean()) :: :ok
  def close(nil, _suspended?), do: :ok

  def close(port, suspended?) do
    case os_pid(port) do
      nil ->
        :ok

      pid ->
        if suspended?, do: kill(pid, "CONT")
        kill(pid, "TERM")
        await_exit(port, pid)
    end

    try do
      Port.close(port)
      :ok
    rescue
      ArgumentError -> :ok
    end
  end

  # An encoder can finish its work and then hang on exit, ignoring TERM. KILL cannot be
  # ignored, so its exit status follows promptly.
  defp await_exit(port, pid) do
    receive do
      {^port, {:exit_status, _status}} -> :ok
    after
      @kill_after_ms ->
        kill(pid, "KILL")

        receive do
          {^port, {:exit_status, _status}} -> :ok
        after
          @killed_wait_ms -> :ok
        end
    end
  end

  defp os_pid(port) do
    case Port.info(port, :os_pid) do
      {:os_pid, pid} -> pid
      _ -> nil
    end
  end

  # The slim runtime image has no kill binary (procps), so use the shell builtin.
  defp kill(nil, _name), do: {:error, :process_missing}

  defp kill(pid, name) do
    {_, status} =
      System.cmd("sh", ["-c", "kill -#{name} \"$1\"", "sh", Integer.to_string(pid)],
        stderr_to_stdout: true
      )

    if status == 0, do: :ok, else: {:error, :process_missing}
  end
end
