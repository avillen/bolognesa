defmodule Bolognesa.Playback.Application.UseCases.ListVideoCandidates do
  @moduledoc "Issue the delivery candidates a browser can probe for a validated video source."

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository
  alias Bolognesa.Playback.Application.Ports.Services.DeliveryExecutor
  alias Bolognesa.Playback.Application.UseCases.AuthorizeSource
  alias Bolognesa.Playback.Application.UseCases.ValidateVideoSource
  alias Bolognesa.Playback.Domain.Policies.Negotiation
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef
  alias Bolognesa.Playback.Domain.ValueObjects.PlaybackCandidate

  @spec call(
          AuthenticatedUser.t() | nil,
          ContentRef.t(),
          integer(),
          non_neg_integer() | nil,
          PlaybackRepository.adapter(),
          DeliveryExecutor.adapter()
        ) ::
          {:ok, Source.t(), [PlaybackCandidate.t()]}
          | {:error, AuthorizeSource.error() | DeliveryExecutor.error() | Negotiation.error()}
  def call(actor, content_ref, file_id, audio_index, repository, executor) do
    with {:ok, source} <-
           ValidateVideoSource.call(actor, content_ref, file_id, repository, executor),
         {:ok, candidates} <- Negotiation.candidates(source, audio_index) do
      {:ok, source, candidates}
    end
  end
end
