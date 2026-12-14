defmodule Bolognesa.Libraries.Infrastructure.Services.BoundedCommand do
  @moduledoc """
  Runs a background tool without a shell at the lowest CPU and IO priority, bounding wall time
  and captured output.
  """

  # Each wrapper execs the next command, so the port's OS process ends up being the tool.
  # `-t` runs the tool even if the kernel refuses the idle IO class.
  @wrappers [{"nice", ["-n", "19"]}, {"ionice", ["-t", "-c", "3"]}]

  @spec run(binary(), [binary()], pos_integer(), pos_integer()) ::
          {:ok, binary()} | {:error, :timeout | :too_large | :tool_unavailable | :failed}
  def run(executable, args, timeout_ms, max_bytes)
      when is_binary(executable) and is_list(args) and timeout_ms > 0 and max_bytes > 0 do
    # Looked up here because a wrapper would report a missing tool as a failed run.
    case System.find_executable(executable) do
      nil ->
        {:error, :tool_unavailable}

      tool ->
        [program | program_args] = low_priority([tool | args])

        port =
          Port.open({:spawn_executable, program}, [
            :binary,
            :exit_status,
            :stderr_to_stdout,
            args: program_args
          ])

        deadline = System.monotonic_time(:millisecond) + timeout_ms
        collect(port, deadline, max_bytes, [], 0)
    end
  rescue
    ArgumentError -> {:error, :tool_unavailable}
    ErlangError -> {:error, :tool_unavailable}
  end

  # A wrapper the system lacks is skipped: macOS has no ionice.
  defp low_priority(command) do
    List.foldr(@wrappers, command, fn {name, options}, wrapped ->
      case System.find_executable(name) do
        nil -> wrapped
        wrapper -> [wrapper | options] ++ wrapped
      end
    end)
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
