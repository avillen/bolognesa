defmodule Bolognesa.Libraries.Infrastructure.Services.FfmpegSubtitleExtractor do
  @moduledoc "Converts one embedded subtitle stream to WebVTT with ffmpeg and rechecks the file after."
  @behaviour Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor

  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Infrastructure.Services.BoundedCommand
  alias Bolognesa.Libraries.Infrastructure.Services.UnchangedMediaFile

  # Reading a large file from the NAS takes minutes; this stays below Oban Lifeline's rescue.
  @timeout_ms 600_000
  @max_bytes 2_097_152

  @impl true
  def extract(library, file, stream_index), do: extract(library, file, stream_index, [])

  @doc "Accepts `:executable`, `:timeout_ms` and `:max_bytes` overrides."
  @spec extract(Library.t(), MediaFile.t(), non_neg_integer(), keyword()) ::
          SubtitleExtractor.result()
  def extract(library, file, stream_index, opts) do
    case UnchangedMediaFile.run(library, file, &convert(&1, stream_index, opts)) do
      {:ok, webvtt} -> {:ok, webvtt}
      {:error, :failed} -> {:error, :unreadable}
      {:error, :too_large} -> {:error, :invalid_output}
      {:error, reason} -> {:error, reason}
    end
  end

  defp convert(path, stream_index, opts) do
    # Quiet: the command's diagnostics would otherwise be mixed into the WebVTT output.
    args =
      ["-nostdin", "-v", "quiet", "-i", path, "-map", "0:#{stream_index}"] ++
        ["-c:s", "webvtt", "-f", "webvtt", "pipe:1"]

    with {:ok, output} <-
           BoundedCommand.run(
             Keyword.get_lazy(opts, :executable, &executable/0),
             args,
             Keyword.get(opts, :timeout_ms, @timeout_ms),
             Keyword.get(opts, :max_bytes, @max_bytes)
           ) do
      if String.starts_with?(output, "WEBVTT") and String.valid?(output),
        do: {:ok, output},
        else: {:error, :invalid_output}
    end
  end

  defp executable do
    name = Application.get_env(:bolognesa, :ffmpeg_executable) || "ffmpeg"
    System.find_executable(name) || name
  end
end
