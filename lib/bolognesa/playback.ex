defmodule Bolognesa.Playback do
  @moduledoc "Authorize audio and video sources for direct or transcode playback."

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Services.DeliveryExecutor
  alias Bolognesa.Playback.Application.UseCases.AuthorizeSource
  alias Bolognesa.Playback.Application.UseCases.AuthorizeTranscodeSession
  alias Bolognesa.Playback.Application.UseCases.FetchPlaybackPosition
  alias Bolognesa.Playback.Application.UseCases.FetchSubtitle
  alias Bolognesa.Playback.Application.UseCases.ListVideoCandidates
  alias Bolognesa.Playback.Application.UseCases.PrepareVideoDelivery
  alias Bolognesa.Playback.Application.UseCases.SavePlaybackPosition
  alias Bolognesa.Playback.Application.UseCases.SelectVideoPlan
  alias Bolognesa.Playback.Application.UseCases.StartTrackPlayback
  alias Bolognesa.Playback.Application.UseCases.StartVideoPlayback
  alias Bolognesa.Playback.Application.UseCases.ValidateVideoSource
  alias Bolognesa.Playback.Domain.Policies.Negotiation
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ReadModels.SubtitleTrack
  alias Bolognesa.Playback.Domain.ReadModels.TranscodeSession
  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef
  alias Bolognesa.Playback.Domain.ValueObjects.DeliveryPlan
  alias Bolognesa.Playback.Domain.ValueObjects.PlaybackCandidate
  alias Bolognesa.Playback.Infrastructure.LocalDeliveryExecutor
  alias Bolognesa.Playback.Infrastructure.LocalMediaFile
  alias Bolognesa.Playback.Infrastructure.Readers.EctoSubtitleReader
  alias Bolognesa.Playback.Infrastructure.Repositories.EctoPlaybackRepository
  alias Bolognesa.Playback.Infrastructure.Repositories.EctoPositionRepository
  alias Bolognesa.Playback.Infrastructure.TranscodeManager

  @type reason :: AuthorizeSource.error()
  @type negotiation_reason ::
          reason() | DeliveryExecutor.error() | Negotiation.error() | :invalid_report
  @type transcode_reason :: reason() | DeliveryExecutor.error() | :invalid_offset
  @type transaction_repository :: atom()

  @doc """
  Authorize and resolve a currently linked, available video source.
  This does not start media delivery or create a transcode session.
  """
  @spec start_video(AuthenticatedUser.t() | nil, ContentRef.t(), integer()) ::
          {:ok, Source.t()} | {:error, reason()}
  def start_video(actor, content_ref, file_id),
    do: StartVideoPlayback.call(actor, content_ref, file_id, EctoPlaybackRepository)

  @doc """
  Read the WebVTT text of an extracted subtitle track, embedded or sidecar, of a video the
  actor can play. With an `offset_ms`, its cues are moved to the time of a converted session starting there.
  """
  @spec fetch_subtitle(
          AuthenticatedUser.t() | nil,
          ContentRef.t(),
          integer(),
          SubtitleTrack.id(),
          non_neg_integer()
        ) :: {:ok, String.t()} | {:error, reason()}
  def fetch_subtitle(actor, content_ref, file_id, track_id, offset_ms \\ 0),
    do:
      FetchSubtitle.call(
        actor,
        content_ref,
        file_id,
        track_id,
        offset_ms,
        EctoPlaybackRepository,
        EctoSubtitleReader
      )

  @doc "Read the account's saved position in a video file, `nil` when there is none."
  @spec fetch_position(AuthenticatedUser.t() | nil, pos_integer()) ::
          {:ok, non_neg_integer() | nil} | {:error, :forbidden | :unavailable}
  def fetch_position(actor, file_id),
    do: FetchPlaybackPosition.call(actor, file_id, EctoPositionRepository)

  @doc """
  Save the account's whole-file position in a video it can play, replacing the earlier one.
  Positions in the first 30 seconds are not kept.
  """
  @spec save_position(AuthenticatedUser.t() | nil, ContentRef.t(), integer(), integer()) ::
          SavePlaybackPosition.result()
  def save_position(actor, content_ref, file_id, position_ms),
    do:
      SavePlaybackPosition.call(
        actor,
        content_ref,
        file_id,
        position_ms,
        EctoPlaybackRepository,
        EctoPositionRepository
      )

  @doc "Clears the account's saved position in the file inside the caller's database transaction."
  @spec clear_position_in_transaction!(transaction_repository(), pos_integer(), pos_integer()) ::
          :ok
  def clear_position_in_transaction!(repo, user_id, file_id),
    do: EctoPositionRepository.delete_in_transaction!(repo, user_id, file_id)

  @spec start_track(AuthenticatedUser.t() | nil, integer(), integer()) ::
          {:ok, Source.t()} | {:error, reason()}
  def start_track(actor, track_id, file_id),
    do: StartTrackPlayback.call(actor, track_id, file_id, EctoPlaybackRepository)

  @spec prepare_video(
          AuthenticatedUser.t() | nil,
          ContentRef.t(),
          pos_integer(),
          DeliveryPlan.t(),
          non_neg_integer(),
          TranscodeSession.replace_reason()
        ) ::
          {:ok, :direct} | {:ok, :transcode, TranscodeSession.t()} | {:error, transcode_reason()}
  def prepare_video(
        actor,
        content_ref,
        file_id,
        plan,
        offset_ms \\ 0,
        replace_reason \\ :version_selected
      ),
      do:
        PrepareVideoDelivery.call(
          actor,
          content_ref,
          file_id,
          plan,
          offset_ms,
          replace_reason,
          EctoPlaybackRepository,
          LocalDeliveryExecutor
        )

  @doc "Issues candidates for the given audio track index, or for the default one when `nil`."
  @spec video_candidates(
          AuthenticatedUser.t() | nil,
          ContentRef.t(),
          integer(),
          non_neg_integer() | nil
        ) ::
          {:ok, Source.t(), [PlaybackCandidate.t()]}
          | {:error, negotiation_reason()}
  def video_candidates(actor, content_ref, file_id, audio_index \\ nil) do
    ListVideoCandidates.call(
      actor,
      content_ref,
      file_id,
      audio_index,
      EctoPlaybackRepository,
      LocalDeliveryExecutor
    )
  end

  @spec select_video_plan(
          AuthenticatedUser.t() | nil,
          ContentRef.t(),
          integer(),
          [PlaybackCandidate.t()],
          map(),
          String.t()
        ) ::
          {:ok, DeliveryPlan.t()} | {:error, SelectVideoPlan.error()}
  def select_video_plan(actor, content_ref, file_id, issued, raw, generation) do
    SelectVideoPlan.call(
      actor,
      content_ref,
      file_id,
      issued,
      raw,
      generation,
      EctoPlaybackRepository
    )
  end

  @spec prepare_original(AuthenticatedUser.t() | nil, ContentRef.t(), integer()) ::
          {:ok, :direct} | {:error, transcode_reason()}
  def prepare_original(actor, content_ref, file_id) do
    with {:ok, _source} <-
           ValidateVideoSource.call(
             actor,
             content_ref,
             file_id,
             EctoPlaybackRepository,
             LocalDeliveryExecutor
           ),
         do: {:ok, :direct}
  end

  @spec video_transcode_session(AuthenticatedUser.t(), ContentRef.t(), integer(), String.t()) ::
          {:ok, TranscodeSession.t()} | {:error, transcode_reason()}
  def video_transcode_session(actor, content_ref, file_id, session_id) do
    AuthorizeTranscodeSession.call(
      actor,
      content_ref,
      file_id,
      session_id,
      EctoPlaybackRepository,
      LocalDeliveryExecutor
    )
  end

  @spec stop_video_transcode(AuthenticatedUser.t(), String.t(), TranscodeManager.stop_reason()) ::
          :ok | {:error, :forbidden}
  def stop_video_transcode(actor, session_id, reason \\ :operator_stop) do
    case TranscodeManager.lookup(session_id) do
      {:ok, %{actor_id: actor_id}} when actor_id == actor.id ->
        TranscodeManager.stop(session_id, reason)

      {:error, :not_found} ->
        :ok

      _ ->
        {:error, :forbidden}
    end
  end

  @spec stop_actor_video_transcode(AuthenticatedUser.t()) :: :ok
  def stop_actor_video_transcode(actor), do: TranscodeManager.stop_by_actor(actor.id)

  @doc "Confirm the actor's session is still alive before resuming it."
  @spec resume_video_transcode(AuthenticatedUser.t(), String.t()) :: :ok | {:error, :not_found}
  def resume_video_transcode(actor, session_id) do
    case TranscodeManager.lookup(session_id) do
      {:ok, %{actor_id: actor_id}} when actor_id == actor.id ->
        TranscodeManager.touch(session_id)

      _ ->
        {:error, :not_found}
    end
  end

  @spec touch_video_transcode(String.t(), non_neg_integer()) :: :ok | {:error, :not_found}
  def touch_video_transcode(session_id, segment),
    do: TranscodeManager.touch(session_id, segment)

  @spec open_source(Source.t()) ::
          {:ok, LocalMediaFile.opened()} | {:error, LocalMediaFile.failure()}
  def open_source(source), do: LocalMediaFile.open(source)

  @doc """
  Whether a transcode session is open on any of the files. Direct playback opens no session:
  each byte range request opens and closes the file. Sessions live in memory, so the answer
  cannot be held by a database lock.
  """
  @spec video_sessions_open?([pos_integer()]) :: boolean()
  def video_sessions_open?(file_ids), do: TranscodeManager.open_on_any?(file_ids)

  @spec video_transcode_status(String.t()) :: :ready | :waiting | :not_found
  def video_transcode_status(session_id), do: TranscodeManager.status(session_id)
end
