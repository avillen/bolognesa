defmodule Bolognesa.Playback.Infrastructure.Readers.EctoSubtitleReader do
  @moduledoc false
  @behaviour Bolognesa.Playback.Application.Ports.Readers.SubtitleReader

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.SubtitleTrackSchema
  alias Bolognesa.Repo

  @impl true
  def fetch_webvtt(file_id, revision, stream_index) do
    Availability.run(fn ->
      query =
        from subtitle in SubtitleTrackSchema,
          where:
            subtitle.media_file_id == ^file_id and subtitle.observed_revision == ^revision and
              subtitle.stream_index == ^stream_index and not is_nil(subtitle.webvtt),
          select: subtitle.webvtt

      case Repo.one(query, log: false) do
        nil -> :not_found
        webvtt -> {:ok, webvtt}
      end
    end)
  end
end
