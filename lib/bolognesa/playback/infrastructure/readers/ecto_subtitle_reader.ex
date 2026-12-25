defmodule Bolognesa.Playback.Infrastructure.Readers.EctoSubtitleReader do
  @moduledoc false
  @behaviour Bolognesa.Playback.Application.Ports.Readers.SubtitleReader

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.SidecarSubtitleSchema
  alias Bolognesa.Infrastructure.Persistence.SubtitleTrackSchema
  alias Bolognesa.Repo

  @doc "The extracted tracks of a file revision, without failed ones."
  @spec extracted(pos_integer(), pos_integer()) :: Ecto.Query.t()
  def extracted(file_id, revision) do
    from subtitle in SubtitleTrackSchema,
      where: subtitle.media_file_id == ^file_id and subtitle.observed_revision == ^revision,
      where: not is_nil(subtitle.webvtt)
  end

  @doc "The converted sidecars of a file, without pending and failed ones."
  @spec converted_sidecars(pos_integer()) :: Ecto.Query.t()
  def converted_sidecars(file_id) do
    from sidecar in SidecarSubtitleSchema,
      where: sidecar.media_file_id == ^file_id and not is_nil(sidecar.webvtt)
  end

  @impl true
  def fetch_webvtt(file_id, _revision, {:sidecar, id}),
    do: fetch(from sidecar in converted_sidecars(file_id), where: sidecar.id == ^id)

  def fetch_webvtt(file_id, revision, stream_index) do
    fetch(
      from subtitle in extracted(file_id, revision),
        where: subtitle.stream_index == ^stream_index
    )
  end

  defp fetch(query) do
    Availability.run(fn ->
      case Repo.one(from(track in query, select: track.webvtt), log: false) do
        nil -> :not_found
        webvtt -> {:ok, webvtt}
      end
    end)
  end
end
