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

  @doc "Accepts the overrides of `FfmpegWebvtt.convert/5`."
  @spec extract(Library.t(), MediaFile.t(), [SubtitleExtractor.stream_index()], keyword()) ::
          SubtitleExtractor.result()
  def extract(library, file, [0], opts) do
    case FfmpegWebvtt.convert(library, file, [0], &normalized_input/2, opts) do
      {:ok, %{0 => {:ok, webvtt}}} -> with_cues(webvtt)
      {:ok, %{0 => {:error, reason}}} -> {:error, reason}
      {:error, reason} -> {:error, reason}
    end
  end

  defp normalized_input(path, directory) do
    copy = Path.join(directory, "input")

    with {:ok, bytes} <- read(path),
         {:ok, text} <- TextEncoding.to_utf8(bytes),
         :ok <- File.write(copy, text) do
      # The format is forced: probing would let the content pick a demuxer that opens other files.
      {:ok, ["-f", format(path), "-i", copy]}
    else
      {:error, :invalid_text} -> {:error, :invalid_output}
      {:error, :too_large} -> {:error, :invalid_output}
      {:error, _reason} -> {:error, :unreadable}
    end
  end

  defp read(path) do
    max_bytes = FfmpegWebvtt.max_track_bytes()

    # One byte past the limit tells a file that is too large without reading it whole.
    with {:ok, read} <-
           File.open(path, [:read, :raw, :binary], &:file.read(&1, max_bytes + 1)) do
      case read do
        {:ok, bytes} when byte_size(bytes) > max_bytes -> {:error, :too_large}
        {:ok, bytes} -> {:ok, bytes}
        :eof -> {:ok, ""}
        {:error, reason} -> {:error, reason}
      end
    end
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
