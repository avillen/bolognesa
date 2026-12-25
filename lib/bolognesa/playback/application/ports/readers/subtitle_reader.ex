defmodule Bolognesa.Playback.Application.Ports.Readers.SubtitleReader do
  @moduledoc "Reads the extracted WebVTT text of one subtitle track, of a file revision or of a sidecar."

  alias Bolognesa.Playback.Domain.ReadModels.SubtitleTrack

  @type adapter :: module()

  @callback fetch_webvtt(
              file_id :: pos_integer(),
              revision :: pos_integer(),
              SubtitleTrack.id()
            ) :: {:ok, String.t()} | :not_found | {:error, :unavailable}
end
