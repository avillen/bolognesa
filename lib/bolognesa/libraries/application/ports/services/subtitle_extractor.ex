defmodule Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor do
  @moduledoc """
  Converts the text subtitle tracks of a physical file, a video or a sidecar, to WebVTT, all in
  one read of the file.
  """
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile

  @type adapter :: module()
  @type stream_index :: non_neg_integer()
  @typedoc "Failures stored for the version, so the tracks are not extracted again."
  @type failure ::
          :unreadable | :invalid_output | :timeout | :tool_unavailable | :source_inaccessible
  @type reason :: failure() | :source_changed | :unsafe_entry
  @typedoc "One track's WebVTT, or why its output was rejected."
  @type track_result :: {:ok, webvtt :: String.t()} | {:error, :invalid_output}
  @type result :: {:ok, %{stream_index() => track_result()}} | {:error, reason()}

  @callback extract(Library.t(), MediaFile.t(), [stream_index()]) :: result()
end
