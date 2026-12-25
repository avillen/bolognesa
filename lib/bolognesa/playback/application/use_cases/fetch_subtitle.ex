defmodule Bolognesa.Playback.Application.UseCases.FetchSubtitle do
  @moduledoc "Reads an offered subtitle track of a video the actor can play, in session time."

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Readers.SubtitleReader
  alias Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository
  alias Bolognesa.Playback.Application.UseCases.AuthorizeSource
  alias Bolognesa.Playback.Application.UseCases.StartVideoPlayback
  alias Bolognesa.Playback.Domain.ReadModels.SubtitleTrack
  alias Bolognesa.Playback.Domain.Services.SubtitleTiming
  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef

  @spec call(
          AuthenticatedUser.t() | nil,
          ContentRef.t(),
          integer(),
          SubtitleTrack.id(),
          non_neg_integer(),
          PlaybackRepository.adapter(),
          SubtitleReader.adapter()
        ) :: {:ok, String.t()} | {:error, AuthorizeSource.error()}
  def call(actor, content_ref, file_id, track_id, offset_ms, repository, reader) do
    with {:ok, source} <- StartVideoPlayback.call(actor, content_ref, file_id, repository),
         :ok <- offered(source, track_id),
         {:ok, webvtt} <- reader.fetch_webvtt(file_id, source.revision, track_id) do
      {:ok, SubtitleTiming.shift(webvtt, offset_ms)}
    else
      :not_found -> {:error, :not_found}
      {:error, _reason} = error -> error
    end
  end

  defp offered(source, track_id) do
    if Enum.any?(source.subtitles, &(&1.supported? and &1.id == track_id)),
      do: :ok,
      else: {:error, :not_found}
  end
end
