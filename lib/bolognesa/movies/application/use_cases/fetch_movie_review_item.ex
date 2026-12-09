defmodule Bolognesa.Movies.Application.UseCases.FetchMovieReviewItem do
  @moduledoc "Authorize correction of a movie file, including files outside the review queue."
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Movies.Application.Dto.MovieReviewItem
  alias Bolognesa.Movies.Application.Ports.Readers.MovieReviewReader
  alias Bolognesa.ReadQuery

  @spec call(AuthenticatedUser.t(), pos_integer(), MovieReviewReader.adapter()) ::
          {:ok, MovieReviewItem.t()} | :not_found | {:error, :forbidden | :unavailable}
  def call(actor, file_id, reader) do
    with :ok <- Accounts.authorize(actor, :admin) do
      if ReadQuery.validate_id(file_id) == :ok, do: fetch(file_id, reader), else: :not_found
    end
  end

  defp fetch(file_id, reader) do
    with {:ok, entry} <- reader.fetch_review_item(file_id),
         do: {:ok, MovieReviewItem.from_domain(entry)}
  end
end
