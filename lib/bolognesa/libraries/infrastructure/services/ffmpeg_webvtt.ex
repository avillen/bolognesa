defmodule Bolognesa.Libraries.Infrastructure.Services.FfmpegWebvtt do
  @moduledoc """
  Converts subtitle streams of a library file to WebVTT in one ffmpeg run, one output file per
  stream in a private temporary directory, and rechecks the file afterwards.
  """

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

  @typedoc "Gives ffmpeg's input arguments for the file's physical path; may use the directory."
  @type input ::
          (path :: String.t(), directory :: String.t() ->
             {:ok, [binary()]} | {:error, SubtitleExtractor.reason()})

  @spec max_track_bytes() :: pos_integer()
  def max_track_bytes, do: @max_track_bytes

  @doc "Accepts `:executable`, `:timeout_ms` and `:max_track_bytes` overrides."
  @spec convert(
          Library.t(),
          MediaFile.t(),
          [SubtitleExtractor.stream_index()],
          input(),
          keyword()
        ) ::
          SubtitleExtractor.result()
  def convert(library, file, stream_indexes, input, opts) do
    directory =
      Path.join(System.tmp_dir!(), "bolognesa-subtitles-#{System.unique_integer([:positive])}")

    File.mkdir_p!(directory)
    File.chmod!(directory, 0o700)

    try do
      convert = fn path ->
        with {:ok, input_args} <- input.(path, directory),
             do: run(input_args, stream_indexes, directory, opts)
      end

      case UnchangedMediaFile.run(library, file, convert) do
        {:ok, tracks} -> {:ok, tracks}
        {:error, :failed} -> {:error, :unreadable}
        {:error, :too_large} -> {:error, :invalid_output}
        {:error, reason} -> {:error, reason}
      end
    after
      File.rm_rf(directory)
    end
  end

  defp run(input_args, stream_indexes, directory, opts) do
    outputs =
      Enum.flat_map(stream_indexes, fn index ->
        ["-map", "0:#{index}", "-c:s", "webvtt", "-f", "webvtt", output(directory, index)]
      end)

    # Quiet: diagnostics share the bounded standard output with nothing else to read.
    args = ["-nostdin", "-v", "quiet"] ++ input_args ++ outputs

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
