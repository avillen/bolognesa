defmodule Bolognesa.Music.Application.Ports.Repositories.ListeningActivityRepository do
  @moduledoc "Appends qualifying plays to the account's listening history."
  alias Bolognesa.Music.Domain.Entities.Track

  @type adapter :: atom()
  @callback record(user_id :: pos_integer(), Track.id()) :: :ok | {:error, :unavailable}
end
