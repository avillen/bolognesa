defmodule Bolognesa.Libraries.Infrastructure.Services.FfmpegSubtitleExtractor do
  @moduledoc "Converts a video's embedded subtitle streams to WebVTT in one ffmpeg read of the file."
  @behaviour Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor

  alias Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Infrastructure.Services.FfmpegWebvtt

  @impl true
  def extract(library, file, stream_indexes), do: extract(library, file, stream_indexes, [])

  @doc "Accepts the overrides of `FfmpegWebvtt.convert/5`."
  @spec extract(Library.t(), MediaFile.t(), [SubtitleExtractor.stream_index()], keyword()) ::
          SubtitleExtractor.result()
  def extract(library, file, stream_indexes, opts) do
    input = fn path, _directory -> {:ok, ["-i", path]} end
    FfmpegWebvtt.convert(library, file, stream_indexes, input, opts)
  end
end
