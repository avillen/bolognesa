defmodule Bolognesa.Movies.Application.Ports.Repositories.WatchedMoviesRepository do
  @moduledoc "Atomic account-scoped watched writes; no inventory references."
  alias Bolognesa.Movies.Domain.ReadModels.Movie

  @type adapter :: module()

  @doc "Atomically upsert the row of a movie the account marked by hand, retaining the greatest timestamp. Adds no play."
  @callback mark(user_id :: pos_integer(), Movie.id(), DateTime.t()) ::
              :ok | {:error, :unavailable}

  @doc "Atomically upsert the row of a movie observed playing, retaining the greatest timestamp, and append one play."
  @callback record(user_id :: pos_integer(), Movie.id(), DateTime.t()) ::
              :ok | {:error, :unavailable}

  @doc "Delete the movie's watched row for the account, keeping its plays. A missing row is a no-op."
  @callback delete(user_id :: pos_integer(), Movie.id()) :: :ok | {:error, :unavailable}
end
