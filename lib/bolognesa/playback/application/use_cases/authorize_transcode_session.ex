defmodule Bolognesa.Playback.Application.UseCases.AuthorizeTranscodeSession do
  @moduledoc """
  Confirm a running session belongs to the actor and its file, then revalidate the source.
  A session whose source no longer matches is stopped.
  """

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository
  alias Bolognesa.Playback.Application.Ports.Services.DeliveryExecutor
  alias Bolognesa.Playback.Application.UseCases.AuthorizeSource
  alias Bolognesa.Playback.Application.UseCases.StartVideoPlayback
  alias Bolognesa.Playback.Domain.ReadModels.TranscodeSession
  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef

  @spec call(
          AuthenticatedUser.t(),
          ContentRef.t(),
          integer(),
          String.t(),
          PlaybackRepository.adapter(),
          DeliveryExecutor.adapter()
        ) ::
          {:ok, TranscodeSession.t()}
          | {:error, AuthorizeSource.error() | DeliveryExecutor.error()}
  def call(actor, content_ref, file_id, session_id, repository, executor) do
    with {:ok, session} <- executor.lookup_session(session_id),
         true <- owned?(session, actor, content_ref, file_id) do
      revalidate(actor, content_ref, file_id, session, repository, executor)
    else
      false -> {:error, :not_found}
      {:error, reason} -> {:error, reason}
    end
  end

  defp owned?(session, actor, content_ref, file_id) do
    session.actor_id == actor.id and session.content_ref == content_ref and
      session.file_id == file_id
  end

  defp revalidate(actor, content_ref, file_id, session, repository, executor) do
    case current_source(actor, content_ref, file_id, session, repository, executor) do
      :ok ->
        {:ok, session}

      {:error, reason} ->
        executor.stop_session(session.id, :source_invalidated)
        {:error, reason}
    end
  end

  defp current_source(actor, content_ref, file_id, session, repository, executor) do
    with {:ok, source} <- StartVideoPlayback.call(actor, content_ref, file_id, repository),
         true <- source.revision == session.revision,
         :ok <- executor.validate(source) do
      :ok
    else
      false -> {:error, :source_changed}
      {:error, reason} -> {:error, reason}
    end
  end
end
