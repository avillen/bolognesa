defmodule Bolognesa.Libraries.Infrastructure.Services.BoundedCommand do
  @moduledoc """
  Runs a background tool at the lowest CPU and IO priority, bounding wall time and captured
  output. No shell interprets the tool's arguments.
  """

  # The shell lowers its own priority and then becomes the tool, so the port's OS process is the
  # tool itself. The tool's arguments must not go through `nice`: the uutils one rejects paths
  # that are not valid UTF-8. A missing `ionice` (macOS) or a refused class changes nothing.
  @low_priority ~S(renice -n 19 -p $$ >/dev/null 2>&1; ionice -t -c 3 -p $$ >/dev/null 2>&1; exec "$@")

  @spec run(binary(), [binary()], pos_integer(), pos_integer()) ::
          {:ok, binary()} | {:error, :timeout | :too_large | :tool_unavailable | :failed}
  def run(executable, args, timeout_ms, max_bytes)
      when is_binary(executable) and is_list(args) and timeout_ms > 0 and max_bytes > 0 do
    # Looked up here because the shell would report a missing tool as a failed run.
    case System.find_executable(executable) do
      nil ->
        {:error, :tool_unavailable}

      tool ->
        port =
          Port.open({:spawn_executable, "/bin/sh"}, [
            :binary,
            :exit_status,
            :stderr_to_stdout,
            args: ["-c", @low_priority, "sh", tool | args]
          ])

        deadline = System.monotonic_time(:millisecond) + timeout_ms
        collect(port, deadline, max_bytes, [], 0)
    end
  rescue
    ArgumentError -> {:error, :tool_unavailable}
    ErlangError -> {:error, :tool_unavailable}
  end

  defp collect(port, deadline, max_bytes, chunks, size) do
    remaining = max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {^port, {:data, data}} ->
        new_size = size + byte_size(data)

        if new_size > max_bytes do
          stop(port)
          {:error, :too_large}
        else
          collect(port, deadline, max_bytes, [data | chunks], new_size)
        end

      {^port, {:exit_status, 0}} ->
        {:ok, chunks |> Enum.reverse() |> IO.iodata_to_binary()}

      {^port, {:exit_status, _}} ->
        {:error, :failed}
    after
      remaining ->
        stop(port)
        {:error, :timeout}
    end
  end

  # Port.close/1 only closes the pipes; the OS process would keep reading the file.
  defp stop(port) do
    with {:os_pid, pid} <- Port.info(port, :os_pid) do
      System.cmd("sh", ["-c", "kill -KILL \"$1\" 2>/dev/null", "sh", Integer.to_string(pid)])
    end

    Port.close(port)
  rescue
    # The process may have exited while it was being killed.
    ArgumentError -> true
  end
end
