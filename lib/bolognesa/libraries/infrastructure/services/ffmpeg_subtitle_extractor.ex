defmodule Bolognesa.Libraries.Infrastructure.Services.FfmpegSubtitleExtractor do
  @moduledoc """
  Converts embedded subtitle streams to WebVTT in one ffmpeg read of the file, one output file
  per track in a private temporary directory, and rechecks the file afterwards.
  """
  @behaviour Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor

  alias Bolognesa.Infrastructure.Services.FfmpegExecutable
  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Infrastructure.Services.BoundedCommand
  alias Bolognesa.Libraries.Infrastructure.Services.UnchangedMediaFile

  # Reading a large file from the NAS takes minutes; this stays below Oban Lifeline's rescue.
  @timeout_ms 600_000
  @max_track_bytes 2_097_152
  # The tracks go to files; anything on standard output is quiet-mode noise.
  @max_output_bytes 65_536

  @impl true
  def extract(library, file, stream_indexes), do: extract(library, file, stream_indexes, [])

  @doc "Accepts `:executable`, `:timeout_ms` and `:max_track_bytes` overrides."
  @spec extract(Library.t(), MediaFile.t(), [SubtitleExtractor.stream_index()], keyword()) ::
          SubtitleExtractor.result()
  def extract(library, file, stream_indexes, opts) do
    directory =
      Path.join(System.tmp_dir!(), "bolognesa-subtitles-#{System.unique_integer([:positive])}")

    File.mkdir_p!(directory)
    File.chmod!(directory, 0o700)

    try do
      case UnchangedMediaFile.run(library, file, &convert(&1, stream_indexes, directory, opts)) do
        {:ok, tracks} -> {:ok, tracks}
        {:error, :failed} -> {:error, :unreadable}
        {:error, :too_large} -> {:error, :invalid_output}
        {:error, reason} -> {:error, reason}
      end
    after
      File.rm_rf(directory)
    end
  end

  defp convert(path, stream_indexes, directory, opts) do
    outputs =
      Enum.flat_map(stream_indexes, fn index ->
        ["-map", "0:#{index}", "-c:s", "webvtt", "-f", "webvtt", output(directory, index)]
      end)

    # Quiet: diagnostics share the bounded standard output with nothing else to read.
    args = ["-nostdin", "-v", "quiet", "-i", path] ++ outputs

    with {:ok, executable} <- executable(opts),
         {:ok, _output} <-
           BoundedCommand.run(
             executable,
             args,
             Keyword.get(opts, :timeout_ms, @timeout_ms),
             @max_output_bytes
           ) do
      max_bytes = Keyword.get(opts, :max_track_bytes, @max_track_bytes)
      {:ok, Map.new(stream_indexes, &{&1, read(output(directory, &1), max_bytes)})}
    end
  end

  defp executable(opts) do
    case Keyword.fetch(opts, :executable) do
      {:ok, executable} -> {:ok, executable}
      :error -> FfmpegExecutable.find()
    end
  end

  defp output(directory, index), do: Path.join(directory, "#{index}.vtt")

  defp read(path, max_bytes) do
    with {:ok, %{size: size}} when size <= max_bytes <- File.stat(path),
         {:ok, "WEBVTT" <> _ = webvtt} <- File.read(path),
         true <- String.valid?(webvtt) do
      {:ok, webvtt}
    else
      _ -> {:error, :invalid_output}
    end
  end
end
