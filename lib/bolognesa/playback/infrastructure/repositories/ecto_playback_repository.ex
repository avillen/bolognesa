defmodule Bolognesa.Playback.Infrastructure.Repositories.EctoPlaybackRepository do
  @moduledoc false
  @behaviour Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.InspectionSchema
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MovieIdentificationSchema
  alias Bolognesa.Infrastructure.Persistence.MusicImportSchema
  alias Bolognesa.Infrastructure.Persistence.MusicTrackSchema
  alias Bolognesa.Infrastructure.Persistence.SeriesIdentificationEpisodeSchema
  alias Bolognesa.Infrastructure.Persistence.SeriesIdentificationSchema
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ReadModels.SubtitleTrack
  alias Bolognesa.Playback.Domain.ReadModels.TechnicalTrack
  alias Bolognesa.Playback.Infrastructure.Readers.EctoSubtitleReader
  alias Bolognesa.Repo

  @impl true
  def fetch_video_source({:movie, id}, file_id) when is_integer(id) and id > 0 do
    base =
      from identification in MovieIdentificationSchema,
        where: identification.movie_id == ^id,
        select: identification

    video_source(base, :movie, file_id)
  end

  def fetch_video_source({:episode, id}, file_id) when is_integer(id) and id > 0 do
    base =
      from identification in SeriesIdentificationSchema,
        join: relation in SeriesIdentificationEpisodeSchema,
        on: relation.identification_id == identification.id,
        where: relation.episode_id == ^id,
        select: identification

    video_source(base, :series, file_id)
  end

  def fetch_video_source(_, _), do: :not_found

  defp video_source(base, content_type, file_id) do
    Availability.run(fn ->
      query =
        from identification in subquery(base),
          join: file in MediaFileSchema,
          on: file.id == identification.media_file_id,
          join: library in LibrarySchema,
          on: library.id == file.library_id,
          left_join: inspection in InspectionSchema,
          on:
            inspection.media_file_id == file.id and
              inspection.observed_revision == file.revision and
              inspection.state == :succeeded,
          where: file.id == ^file_id and library.content_type == ^content_type,
          where: identification.state in [:automatic, :manual],
          select: {file, library.path, inspection}

      video_result(Repo.one(query, log: false))
    end)
  end

  defp video_result(nil), do: :not_found
  defp video_result({%{availability: :missing}, _, _}), do: {:error, :missing}

  defp video_result({file, path, nil}),
    do: {:ok, file |> source(path, nil, nil, []) |> with_subtitles(file)}

  defp video_result({file, path, inspection}) do
    tracks = tracks(inspection.tracks)
    source = source(file, path, inspection.format, inspection.duration_ms, tracks)
    {:ok, with_subtitles(source, file)}
  end

  # Runs on every media request; any video may have sidecars, so each pays their indexed read.
  defp with_subtitles(%{tracks: tracks} = source, file) do
    embedded = SubtitleTrack.offered(tracks, extracted_subtitles(file, tracks))
    %{source | subtitles: embedded ++ sidecar_subtitles(file)}
  end

  defp sidecar_subtitles(file) do
    Repo.all(
      from(sidecar in EctoSubtitleReader.converted_sidecars(file.id),
        order_by: sidecar.file_name,
        select: {sidecar.id, sidecar.language, sidecar.forced}
      ),
      log: false
    )
    |> Enum.map(fn {id, language, forced?} ->
      %SubtitleTrack{
        id: {:sidecar, id},
        language: language,
        forced?: forced?,
        supported?: true
      }
    end)
  end

  # Only files with embedded subtitle tracks pay for this lookup.
  defp extracted_subtitles(file, tracks) do
    if Enum.any?(tracks, &(&1.kind == :subtitle)) do
      Repo.all(
        from(subtitle in EctoSubtitleReader.extracted(file.id, file.revision),
          select: subtitle.stream_index
        ),
        log: false
      )
    else
      []
    end
  end

  @impl true
  def fetch_track_source(track_id, file_id) do
    Availability.run(fn ->
      query =
        from(track in MusicTrackSchema,
          join: file in MediaFileSchema,
          on: file.id == track.media_file_id,
          join: library in LibrarySchema,
          on: library.id == file.library_id,
          join: inspection in InspectionSchema,
          on: inspection.media_file_id == file.id,
          join: import_state in MusicImportSchema,
          on: import_state.media_file_id == file.id,
          where: track.id == ^track_id,
          where: file.id == ^file_id,
          where:
            library.content_type == :music and
              track.library_id == library.id,
          where: inspection.state == :succeeded,
          where:
            inspection.observed_revision == file.revision and
              track.observed_revision == file.revision and
              track.inspection_token == inspection.token,
          where:
            import_state.state == :succeeded and
              import_state.inspection_token == inspection.token and
              import_state.observed_revision == file.revision,
          select: {file, library.path, inspection}
        )

      music_source(Repo.one(query, log: false))
    end)
  end

  defp music_source(nil), do: :not_found
  defp music_source({%{availability: :missing}, _path, _inspection}), do: {:error, :missing}

  defp music_source({file, path, inspection}) do
    source_tracks = tracks(inspection.tracks)

    if Enum.any?(source_tracks, &(&1.kind == :audio)) do
      {:ok, source(file, path, inspection.format, inspection.duration_ms, source_tracks)}
    else
      :not_found
    end
  end

  defp source(file, path, format, duration_ms, tracks) do
    %Source{
      path: path,
      relative_path: file.relative_path,
      size_bytes: file.size_bytes,
      modified_at: file.modified_at,
      revision: file.revision,
      format: format,
      duration_ms: duration_ms,
      tracks: tracks
    }
  end

  defp tracks(%{"items" => items}) when is_list(items) do
    Enum.flat_map(items, fn row ->
      case row do
        %{"kind" => kind, "codec" => codec} when kind in ["video", "audio", "subtitle"] ->
          [
            %TechnicalTrack{
              kind: track_kind(kind),
              codec: codec,
              codec_string: row["codec_string"],
              width: row["width"],
              height: row["height"],
              channels: row["channels"],
              language: row["language"],
              index: row["index"],
              profile: row["profile"],
              level: row["level"],
              pixel_format: row["pixel_format"],
              bit_depth: row["bit_depth"],
              frame_rate: row["frame_rate"],
              bit_rate: row["bit_rate"],
              sample_rate: row["sample_rate"],
              default?: row["default?"],
              forced?: row["forced?"],
              attached_picture?: row["attached_picture?"],
              color_transfer: row["color_transfer"],
              color_primaries: row["color_primaries"],
              color_space: row["color_space"]
            }
          ]

        _ ->
          []
      end
    end)
  end

  defp tracks(_), do: []

  defp track_kind("video"), do: :video
  defp track_kind("audio"), do: :audio
  defp track_kind("subtitle"), do: :subtitle
end
