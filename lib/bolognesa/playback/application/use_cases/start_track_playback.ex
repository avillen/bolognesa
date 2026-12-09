defmodule Bolognesa.Playback.Application.UseCases.StartTrackPlayback do
  @moduledoc "Authorize and select a currently linked music track file."

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository
  alias Bolognesa.Playback.Application.UseCases.AuthorizeSource
  alias Bolognesa.Playback.Domain.ReadModels.Source

  @spec call(AuthenticatedUser.t() | nil, integer(), integer(), PlaybackRepository.adapter()) ::
          {:ok, Source.t()} | {:error, AuthorizeSource.error()}
  def call(actor, track_id, file_id, repository) do
    valid? = is_integer(track_id) and track_id > 0 and is_integer(file_id) and file_id > 0

    AuthorizeSource.call(actor, valid?, fn ->
      repository.fetch_track_source(track_id, file_id)
    end)
  end
end
