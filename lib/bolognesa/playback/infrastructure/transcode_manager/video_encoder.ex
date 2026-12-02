defmodule Bolognesa.Playback.Infrastructure.TranscodeManager.VideoEncoder do
  @moduledoc """
  Resolve the video encoder backend at boot: the configured one when a short probe encode
  succeeds on this host, otherwise libx264, so a missing device never breaks playback.
  """
  alias Bolognesa.Playback.Domain.Policies.Negotiation
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegArgs
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.FfmpegProcess
  alias Bolognesa.Playback.Infrastructure.TranscodeManager.Telemetry

  @type backend :: :software | :vaapi | :rkmpp

  @probe_timeout 4_000

  @doc "Probe the configured backend and keep the effective one for new sessions."
  @spec resolve() :: backend()
  def resolve do
    configured = Application.get_env(:bolognesa, :video_encoder, :software)
    # A task keeps late port messages out of the caller's mailbox.
    effective = Task.await(Task.async(fn -> probe(configured) end), :infinity)
    :persistent_term.put(__MODULE__, effective)
    effective
  end

  @spec effective() :: backend()
  def effective, do: :persistent_term.get(__MODULE__, :software)

  @spec h264_profile(backend()) :: Negotiation.h264_profile()
  def h264_profile(:software), do: :constrained_baseline
  def h264_profile(_hardware), do: :main

  @doc """
  Return `backend` when a one-second encode with it succeeds within `timeout` milliseconds,
  otherwise `:software`.
  """
  @spec probe(backend(), non_neg_integer()) :: backend()
  def probe(backend, timeout \\ @probe_timeout)
  def probe(:software, _timeout), do: :software

  def probe(backend, timeout) do
    started = System.monotonic_time(:millisecond)

    result =
      with {:ok, executable} <- FfmpegProcess.executable(),
           {:ok, port} <- FfmpegProcess.open(executable, FfmpegArgs.probe(backend)) do
        await(port, started + timeout)
      else
        {:error, :tool_unavailable} -> :tool_unavailable
      end

    Telemetry.emit_probe(backend, result, System.monotonic_time(:millisecond) - started)
    if result == :ready, do: backend, else: :software
  end

  defp await(port, deadline) do
    receive do
      {^port, {:exit_status, 0}} -> :ready
      {^port, {:exit_status, _status}} -> :failed
      {^port, {:data, _output}} -> await(port, deadline)
    after
      max(deadline - System.monotonic_time(:millisecond), 0) ->
        FfmpegProcess.close(port, false)
        :timeout
    end
  end
end
