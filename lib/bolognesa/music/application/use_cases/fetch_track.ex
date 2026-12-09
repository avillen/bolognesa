defmodule Bolognesa.Music.Application.UseCases.FetchTrack do
  @moduledoc "Authorize and return one currently available music track."
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Music.Application.Ports.Readers.TracksReader
  alias Bolognesa.Music.Domain.ReadModels.TrackRow
  alias Bolognesa.ReadQuery

  @type result :: {:ok, TrackRow.t()} | :not_found | {:error, :forbidden | :unavailable}
  @spec call(AuthenticatedUser.t() | nil, integer(), TracksReader.adapter()) :: result()
  def call(actor, track_id, reader) do
    with :ok <- Accounts.authorize(actor, :browse),
         :ok <- ReadQuery.validate_lookup_id(track_id) do
      reader.fetch_track(track_id)
    end
  end
end
