defmodule Bolognesa.Playback.Application.UseCases.StartVideoPlayback do
  @moduledoc "Authorize and select a currently linked movie or episode video file."

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository
  alias Bolognesa.Playback.Application.UseCases.AuthorizeSource
  alias Bolognesa.Playback.Domain.ReadModels.Source
  alias Bolognesa.Playback.Domain.ValueObjects.ContentRef

  @spec call(
          AuthenticatedUser.t() | nil,
          ContentRef.t(),
          integer(),
          PlaybackRepository.adapter()
        ) :: {:ok, Source.t()} | {:error, AuthorizeSource.error()}
  def call(actor, content_ref, file_id, repository) do
    valid? = ContentRef.valid?(content_ref) and is_integer(file_id) and file_id > 0

    AuthorizeSource.call(actor, valid?, fn ->
      repository.fetch_video_source(content_ref, file_id)
    end)
  end
end
