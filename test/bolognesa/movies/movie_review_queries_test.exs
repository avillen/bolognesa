defmodule Bolognesa.Movies.MovieReviewQueriesTest do
  alias Bolognesa.MovieIdentificationFixtures
  alias Ecto.Changeset
  alias Ecto.UUID
  use Bolognesa.DataCase, async: false

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MovieIdentificationSchema
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Movies
  alias Bolognesa.Movies.Application.Dto.MovieReviewItem
  alias Bolognesa.Movies.Application.UseCases.ListMovieReviewItems.Response, as: MovieReviewPage
  alias Bolognesa.Movies.Domain.Entities.Identification, as: IdentificationDecision
  alias Bolognesa.Movies.Domain.ReadModels.ReviewMovie
  alias Bolognesa.Movies.Domain.ReadModels.ReviewMovieFile
  alias Bolognesa.Movies.Infrastructure.Readers.EctoMovieReviewReader

  test "splits the queue into what can be resolved and the rest, for administrators only" do
    library =
      Repo.insert!(LibrarySchema.changeset(%LibrarySchema{}, %{name: "Review", path: "/review"}))

    for {name, state} <- [
          {"a.mkv", :pending},
          {"b.mkv", :failed},
          {"c.mkv", :manual_unidentified}
        ] do
      file =
        Repo.insert!(
          MediaFileSchema.changeset(%MediaFileSchema{}, %{
            library_id: library.id,
            relative_path: name,
            size_bytes: 1,
            modified_at: DateTime.utc_now(),
            last_seen_generation: UUID.generate()
          })
        )

      Repo.insert!(
        MovieIdentificationSchema.changeset(%MovieIdentificationSchema{}, %{
          media_file_id: file.id,
          observed_revision: 1,
          token: UUID.generate(),
          state: state,
          origin: if(state == :manual_unidentified, do: :manual, else: nil)
        })
      )
    end

    movie =
      Repo.insert!(
        movie_changeset(%{
          provider: :tmdb,
          provider_id: 42,
          title: "Película dudosa"
        })
      )

    linked_file =
      Repo.insert!(
        MediaFileSchema.changeset(%MediaFileSchema{}, %{
          library_id: library.id,
          relative_path: "d.mkv",
          size_bytes: 1,
          modified_at: DateTime.utc_now(),
          last_seen_generation: UUID.generate()
        })
      )

    MovieIdentificationFixtures.insert_decision!(
      %{
        media_file_id: linked_file.id,
        observed_revision: 1,
        token: UUID.generate(),
        state: :automatic,
        origin: :automatic,
        needs_review: true
      },
      movie.id
    )

    admin = %AuthenticatedUser{id: 1, role: :admin}
    assert {:error, :forbidden} = Movies.list_review_items(nil, 1)

    assert {:ok, %MovieReviewPage{items: items, total: 2, page_size: 24}} =
             Movies.list_review_items(admin, 1)

    assert Enum.map(items, &{&1.filename, &1.reviewable?}) == [{"b.mkv", true}, {"d.mkv", true}]
    assert List.last(items).movie_title == "Película dudosa"
    assert List.last(items).suggested_title == "Película dudosa"
    assert hd(items).suggested_title == "b"

    assert {:ok, %MovieReviewPage{items: others, total: 2}} =
             Movies.list_review_items(admin, 1, :other)

    assert Enum.map(others, &{&1.filename, &1.manual?}) == [{"a.mkv", false}, {"c.mkv", true}]

    assert {:ok, {[{%IdentificationDecision{}, file, nil}, last], 2, 24}} =
             EctoMovieReviewReader.list_review_items(:review, 1)

    assert file.__struct__ == ReviewMovieFile
    assert file.relative_path == "b.mkv"
    assert {_, _, %ReviewMovie{id: movie_id, title: "Película dudosa"}} = last
    assert movie_id == movie.id

    missing = Repo.get!(MediaFileSchema, linked_file.id)
    missing |> Changeset.change(availability: :missing) |> Repo.update!()
    assert {:ok, %{total: 1}} = Movies.list_review_items(admin, 1)
    assert {:ok, %{total: 3}} = Movies.list_review_items(admin, 1, :other)
  end

  test "fetches a confirmed movie file outside the review queue for correction" do
    admin = %AuthenticatedUser{id: 1, role: :admin}
    library = Repo.insert!(%LibrarySchema{name: "Movies", path: "/fetch-movies"})
    movie = Repo.insert!(movie_changeset(%{provider_id: 43, title: "Película confirmada"}))
    file = insert_file!(library.id, "carpeta/Confirmada.mkv")

    MovieIdentificationFixtures.insert_decision!(
      %{
        media_file_id: file.id,
        observed_revision: 1,
        token: UUID.generate(),
        state: :automatic,
        origin: :automatic
      },
      movie.id
    )

    assert {:ok, %MovieReviewItem{} = item} = Movies.fetch_review_item(admin, file.id)
    assert {item.filename, item.movie_title} == {"Confirmada.mkv", "Película confirmada"}

    assert {:error, :forbidden} =
             Movies.fetch_review_item(%AuthenticatedUser{id: 2, role: :member}, file.id)

    assert Movies.fetch_review_item(admin, 0) == :not_found
    assert Movies.fetch_review_item(admin, file.id + 1_000) == :not_found
    assert EctoMovieReviewReader.fetch_review_item(file.id + 1_000) == :not_found

    series =
      Repo.insert!(%LibrarySchema{name: "Series", path: "/fetch-series", content_type: :series})

    series_file = insert_file!(series.id, "Serie S01E01.mkv")

    Repo.insert!(
      MovieIdentificationSchema.changeset(%MovieIdentificationSchema{}, %{
        media_file_id: series_file.id,
        observed_revision: 1,
        token: UUID.generate(),
        state: :pending
      })
    )

    assert Movies.fetch_review_item(admin, series_file.id) == :not_found
  end

  defp insert_file!(library_id, path) do
    Repo.insert!(
      MediaFileSchema.changeset(%MediaFileSchema{}, %{
        library_id: library_id,
        relative_path: path,
        size_bytes: 1,
        modified_at: DateTime.utc_now(),
        last_seen_generation: UUID.generate()
      })
    )
  end

  defp movie_changeset(attrs),
    do: MovieSchema.changeset(%MovieSchema{}, Map.put_new(attrs, :provider, :tmdb))
end
