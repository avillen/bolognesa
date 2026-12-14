defmodule Bolognesa.Playback.Infrastructure.Readers.EctoSubtitleReader do
  @moduledoc false
  @behaviour Bolognesa.Playback.Application.Ports.Readers.SubtitleReader

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.SubtitleTrackSchema
  alias Bolognesa.Repo

  @doc "The extracted tracks of a file revision, without failed ones."
  @spec extracted(pos_integer(), pos_integer()) :: Ecto.Query.t()
  def extracted(file_id, revision) do
    from subtitle in SubtitleTrackSchema,
      where: subtitle.media_file_id == ^file_id and subtitle.observed_revision == ^revision,
      where: not is_nil(subtitle.webvtt)
  end

  @impl true
  def fetch_webvtt(file_id, revision, stream_index) do
    Availability.run(fn ->
      query =
        from subtitle in extracted(file_id, revision),
          where: subtitle.stream_index == ^stream_index,
          select: subtitle.webvtt

      case Repo.one(query, log: false) do
        nil -> :not_found
        webvtt -> {:ok, webvtt}
      end
    end)
  end
end
