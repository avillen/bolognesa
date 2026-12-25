defmodule Bolognesa.Movies.Application.UseCases.ListMovieReviewItems do
  @moduledoc "Authorize paginated identification review."

  alias Bolognesa.Accounts
  alias Bolognesa.Movies.Application.Dto.MovieReviewItem
  alias Bolognesa.Movies.Application.Ports.Readers.MovieReviewReader
  alias Bolognesa.Movies.Application.UseCases.ListMovieReviewItems.Response, as: MovieReviewPage
  alias Bolognesa.ReadQuery

  @spec call(
          Bolognesa.Accounts.Domain.Entities.AuthenticatedUser.t(),
          MovieReviewReader.queue(),
          pos_integer(),
          MovieReviewReader.adapter()
        ) ::
          {:ok, MovieReviewPage.t()} | {:error, :forbidden | :invalid_page | :unavailable}
  def call(actor, queue, page, reader) do
    with :ok <- Accounts.authorize(actor, :admin),
         :ok <- ReadQuery.validate_page(page),
         {:ok, {entries, total, page_size}} <- reader.list_review_items(queue, page) do
      {:ok,
       %MovieReviewPage{
         items: Enum.map(entries, &MovieReviewItem.from_domain/1),
         total: total,
         page_size: page_size
       }}
    end
  end
end
