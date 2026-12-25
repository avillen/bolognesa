defmodule Bolognesa.Movies.Infrastructure.Readers.EctoMovieReviewReader do
  @moduledoc false
  @behaviour Bolognesa.Movies.Application.Ports.Readers.MovieReviewReader

  import Ecto.Query

  alias Bolognesa.Infrastructure.Persistence.Availability
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MovieIdentificationSchema
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Movies.Domain.ReadModels.ReviewMovie
  alias Bolognesa.Movies.Domain.ReadModels.ReviewMovieFile
  alias Bolognesa.Movies.Infrastructure.Repositories.IdentificationMapper
  alias Bolognesa.Repo

  @page_size 24

  @impl true
  def list_review_items(queue, page) do
    Availability.run(fn ->
      base =
        from [identification] in movie_files(),
          where:
            identification.state in [:pending, :failed, :unmatched, :manual_unidentified] or
              identification.needs_review == true

      base = where(base, ^queue_filter(queue))
      total = Repo.aggregate(base, :count, :id, log: false)

      rows =
        Repo.all(
          from([identification, file] in base,
            left_join: movie in MovieSchema,
            on: movie.id == identification.movie_id,
            order_by: identification.media_file_id,
            limit: @page_size,
            offset: ^((page - 1) * @page_size),
            select: {identification, file, movie}
          ),
          log: false
        )

      {:ok, {Enum.map(rows, &entry/1), total, @page_size}}
    end)
  end

  defp queue_filter(:review), do: reviewable()

  defp queue_filter(:other) do
    reviewable = reviewable()
    dynamic(not (^reviewable))
  end

  defp reviewable do
    dynamic(
      [identification, file],
      file.availability == :available and
        identification.state not in [:pending, :manual_unidentified] and
        (identification.state in [:unmatched, :failed] or identification.needs_review)
    )
  end

  @impl true
  def fetch_review_item(file_id) do
    Availability.run(fn ->
      row =
        Repo.one(
          from([identification, file] in movie_files(),
            left_join: movie in MovieSchema,
            on: movie.id == identification.movie_id,
            where: file.id == ^file_id,
            select: {identification, file, movie}
          ),
          log: false
        )

      if row, do: {:ok, entry(row)}, else: :not_found
    end)
  end

  defp movie_files do
    from identification in MovieIdentificationSchema,
      join: file in MediaFileSchema,
      on: file.id == identification.media_file_id,
      join: library in LibrarySchema,
      on: library.id == file.library_id,
      where: library.content_type == :movie
  end

  defp entry({identification, file, movie}) do
    {
      IdentificationMapper.to_domain(identification),
      %ReviewMovieFile{
        id: file.id,
        relative_path: file.relative_path,
        availability: file.availability
      },
      to_movie(movie)
    }
  end

  defp to_movie(nil), do: nil
  defp to_movie(movie), do: %ReviewMovie{id: movie.id, title: movie.title}
end
