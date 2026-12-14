defmodule Bolognesa.Playback.Application.UseCases.SavePlaybackPosition do
  @moduledoc "Keep the account's whole-file position in a video it can play; early positions are not kept."

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository
  alias Bolognesa.Playback.Application.Ports.Repositories.PositionRepository
  alias Bolognesa.Playback.Application.UseCases.AuthorizeSource
  alias Bolognesa.Playback.Application.UseCases.StartVideoPlayback
  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef

  # Resuming within the first half minute is not worth asking about.
  @minimum_ms 30_000
  @maximum_ms 2_147_483_647

  @type result :: :ok | {:error, AuthorizeSource.error()}

  @spec call(
          AuthenticatedUser.t() | nil,
          ContentRef.t(),
          integer(),
          integer(),
          PlaybackRepository.adapter(),
          PositionRepository.adapter()
        ) :: result()
  def call(_actor, _content_ref, _file_id, position_ms, _playback, _positions)
      when position_ms not in @minimum_ms..@maximum_ms//1,
      do: :ok

  def call(actor, content_ref, file_id, position_ms, playback_repository, position_repository) do
    with {:ok, _source} <-
           StartVideoPlayback.call(actor, content_ref, file_id, playback_repository),
         do: position_repository.save(actor.id, file_id, position_ms, DateTime.utc_now())
  end
end
