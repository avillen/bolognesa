defmodule Bolognesa.Libraries.Infrastructure.Services.FfmpegSidecarExtractor do
  @moduledoc """
  Converts a subtitle file to WebVTT, its only stream being 0. ffmpeg reads a private copy
  normalized to UTF-8, never the file itself.
  """
  @behaviour Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor

  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Infrastructure.Services.FfmpegSidecarExtractor.TextEncoding
  alias Bolognesa.Libraries.Infrastructure.Services.FfmpegWebvtt

  @impl true
  def extract(library, file, stream_indexes), do: extract(library, file, stream_indexes, [])

  @doc """
  Accepts the overrides of `FfmpegWebvtt.convert/5`, where `:max_track_bytes` also limits the
  sidecar's own size, and `:read` and `:write` for its bytes and its normalized copy.
  """
  @spec extract(Library.t(), MediaFile.t(), [SubtitleExtractor.stream_index()], keyword()) ::
          SubtitleExtractor.result()
  def extract(library, file, [0], opts) do
    input = &normalized_input(&1, &2, opts)

    case FfmpegWebvtt.convert(library, file, [0], input, opts) do
      {:ok, %{0 => {:ok, webvtt}}} -> with_cues(webvtt)
      {:ok, %{0 => {:error, reason}}} -> {:error, reason}
      {:error, reason} -> {:error, reason}
    end
  end

  defp normalized_input(path, directory, opts) do
    copy = Path.join(directory, "input")

    with {:ok, bytes} <- source_bytes(path, opts),
         {:ok, text} <- TextEncoding.to_utf8(bytes),
         :ok <- write_copy(copy, text, opts) do
      # The format is forced: probing would let the content pick a demuxer that opens other files.
      {:ok, ["-f", format(path), "-i", copy]}
    else
      {:error, :invalid_text} -> {:error, :invalid_output}
      {:error, reason} -> {:error, reason}
    end
  end

  defp source_bytes(path, opts) do
    max_bytes = Keyword.get(opts, :max_track_bytes, FfmpegWebvtt.max_track_bytes())
    read = Keyword.get(opts, :read, &read/2)

    # One byte past the limit tells a file that is too large without reading it whole.
    case read.(path, max_bytes + 1) do
      {:ok, bytes} when byte_size(bytes) > max_bytes -> {:error, :invalid_output}
      {:ok, bytes} -> {:ok, bytes}
      :eof -> {:ok, ""}
      {:error, reason} when reason in [:eacces, :eperm] -> {:error, :unreadable}
      # Any other error is the disk's or the network's, not the file's: worth another attempt.
      {:error, _reason} -> {:error, :source_inaccessible}
    end
  end

  defp read(path, max_bytes) do
    with {:ok, result} <- File.open(path, [:read, :raw, :binary], &:file.read(&1, max_bytes)),
         do: result
  end

  # Without room for its input, such as on a full disk, the tool cannot run for now.
  defp write_copy(copy, text, opts) do
    write = Keyword.get(opts, :write, &File.write/2)
    with {:error, _reason} <- write.(copy, text), do: {:error, :tool_unavailable}
  end

  defp format(path) do
    case String.downcase(Path.extname(path), :ascii) do
      ".srt" -> "srt"
      ".vtt" -> "webvtt"
    end
  end

  # ffmpeg succeeds with an empty track when the content is not subtitles.
  defp with_cues(webvtt) do
    if String.contains?(webvtt, "-->"),
      do: {:ok, %{0 => {:ok, webvtt}}},
      else: {:error, :invalid_output}
  end
end
