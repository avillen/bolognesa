defmodule Bolognesa.Playback.Application.UseCases.FetchPlaybackPosition do
  @moduledoc "Read the account's saved position in a video file."

  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Repositories.PositionRepository

  @spec call(AuthenticatedUser.t() | nil, pos_integer(), PositionRepository.adapter()) ::
          {:ok, non_neg_integer() | nil} | {:error, :forbidden | :unavailable}
  def call(actor, file_id, repository) do
    with :ok <- Accounts.authorize(actor, :browse),
         do: repository.fetch(actor.id, file_id)
  end
end
