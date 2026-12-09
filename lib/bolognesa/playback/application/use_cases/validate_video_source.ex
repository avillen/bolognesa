defmodule Bolognesa.Playback.Application.UseCases.ValidateVideoSource do
  @moduledoc "Authorize a linked video file and confirm its physical source is still intact."

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository
  alias Bolognesa.Playback.Application.Ports.Services.DeliveryExecutor
  alias Bolognesa.Playback.Application.UseCases.AuthorizeSource
  alias Bolognesa.Playback.Application.UseCases.StartVideoPlayback
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef

  @spec call(
          AuthenticatedUser.t() | nil,
          ContentRef.t(),
          integer(),
          PlaybackRepository.adapter(),
          DeliveryExecutor.adapter()
        ) :: {:ok, Source.t()} | {:error, AuthorizeSource.error() | DeliveryExecutor.error()}
  def call(actor, content_ref, file_id, repository, executor) do
    with {:ok, source} <- StartVideoPlayback.call(actor, content_ref, file_id, repository),
         :ok <- executor.validate(source),
         do: {:ok, source}
  end
end
