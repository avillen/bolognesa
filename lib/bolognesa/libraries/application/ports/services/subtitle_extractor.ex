defmodule Bolognesa.Libraries.Application.Ports.Services.SubtitleExtractor do
  @moduledoc "Converts one embedded text subtitle track of a physical media file to WebVTT."
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile

  @type adapter :: module()
  @typedoc "Failures stored for the revision, so the track is not extracted again."
  @type failure ::
          :unreadable | :invalid_output | :timeout | :tool_unavailable | :source_inaccessible
  @type reason :: failure() | :source_changed | :unsafe_entry
  @type result :: {:ok, webvtt :: String.t()} | {:error, reason()}

  @callback extract(Library.t(), MediaFile.t(), stream_index :: non_neg_integer()) :: result()
end
