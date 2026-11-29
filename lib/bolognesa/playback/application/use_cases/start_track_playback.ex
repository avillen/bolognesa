defmodule Bolognesa.Playback.Application.UseCases.StartTrackPlayback do
  @moduledoc "Authorize and select a currently linked music track file."

  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository
  alias Bolognesa.Playback.Domain.ReadModels.Source

  @spec call(AuthenticatedUser.t(), integer(), integer(), PlaybackRepository.adapter()) ::
          {:ok, Source.t()}
          | {:error, :forbidden | :not_found | :missing | :unavailable}
  def call(actor, track_id, file_id, repository) do
    with :ok <- Accounts.authorize(actor, :browse),
         true <-
           is_integer(track_id) and track_id > 0 and is_integer(file_id) and
             file_id > 0 do
      case repository.fetch_track_source(track_id, file_id) do
        :not_found -> {:error, :not_found}
        result -> result
      end
    else
      false -> {:error, :not_found}
      error -> error
    end
  end
end
