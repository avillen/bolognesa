defmodule Bolognesa.Movies.Infrastructure.Readers.ConfirmedFiles do
  @moduledoc false
  import Ecto.Query
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MovieIdentificationSchema

  @doc "Files whose automatic or manual decision confirms a movie, bound as decision, file."
  @spec query() :: Ecto.Query.t()
  def query do
    from decision in MovieIdentificationSchema,
      join: file in MediaFileSchema,
      on: file.id == decision.media_file_id,
      where: decision.state in [:automatic, :manual]
  end

  @doc "The confirmed files as a subquery, for left joins."
  @spec rows() :: Ecto.Query.t()
  def rows do
    subquery(
      from [decision, file] in query(),
        select: %{
          movie_id: decision.movie_id,
          id: file.id,
          library_id: file.library_id,
          availability: file.availability
        }
    )
  end

  @doc "The movies with a confirmed file in the library."
  @spec movie_ids(pos_integer()) :: Ecto.Query.t()
  def movie_ids(library_id) do
    from [decision, file] in query(),
      where: file.library_id == ^library_id,
      select: decision.movie_id
  end
end
