defmodule Bolognesa.Movies.WatchedMoviesTest do
  use Bolognesa.DataCase, async: true
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.Persistence.MoviePlaySchema
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Infrastructure.Persistence.MovieWatchedSchema
  alias Bolognesa.Infrastructure.Persistence.UserSchema
  alias Bolognesa.MovieIdentificationFixtures
  alias Bolognesa.Movies
  alias Bolognesa.Movies.Application.UseCases.RecordWatchedMovie
  alias Bolognesa.Movies.Infrastructure.Readers.EctoWatchedMoviesReader, as: Reader
  alias Bolognesa.Movies.Infrastructure.Repositories.EctoWatchedMoviesRepository, as: Repository
  alias Bolognesa.SeriesFixtures
  alias Ecto.Changeset
  alias Ecto.UUID

  defmodule FailingRepository do
    @behaviour Bolognesa.Movies.Application.Ports.Repositories.WatchedMoviesRepository
    @impl true
    def mark(_, _, _), do: {:error, :unavailable}
    @impl true
    def record(_, _, _, _), do: {:error, :unavailable}
    @impl true
    def delete(_, _), do: {:error, :unavailable}
  end

  setup do
    actor = actor("viewer@example.com", "admin")
    library = SeriesFixtures.library(:movie)
    movie = movie(1)
    file = SeriesFixtures.file(library.id, "movie.mkv")
    identify(file, movie)
    %{actor: actor, library: library, movie: movie, media_file: file}
  end

  test "authorizes and records one row per account and movie", ctx do
    assert {:error, :forbidden} = Movies.record_watched(nil, ctx.movie.id, ctx.media_file.id)
    assert {:ok, %{last_watched_at: nil}} = Movies.fetch_movie(ctx.actor, ctx.movie.id)

    assert :ok = Movies.record_watched(ctx.actor, ctx.movie.id, ctx.media_file.id)
    assert {:ok, %{last_watched_at: first}} = Movies.fetch_movie(ctx.actor, ctx.movie.id)
    assert :ok = Movies.record_watched(ctx.actor, ctx.movie.id, ctx.media_file.id)
    assert {:ok, %{last_watched_at: second}} = Movies.fetch_movie(ctx.actor, ctx.movie.id)

    assert DateTime.compare(second, first) != :lt
    assert Repo.aggregate(MovieWatchedSchema, :count) == 1

    other = actor("other@example.com")
    assert {:ok, %{last_watched_at: nil}} = Movies.fetch_movie(other, ctx.movie.id)
  end

  test "marks a known movie now and unmarks it per account", ctx do
    assert {:error, :forbidden} = Movies.mark_watched(nil, ctx.movie.id)
    assert {:error, :forbidden} = Movies.unmark_watched(nil, ctx.movie.id)
    assert {:error, :not_found} = Movies.mark_watched(ctx.actor, 99_999_999)

    other = actor("other@example.com")
    assert :ok = Movies.mark_watched(ctx.actor, ctx.movie.id)
    assert :ok = Movies.mark_watched(other, ctx.movie.id)
    assert {:ok, %{last_watched_at: %DateTime{}}} = Movies.fetch_movie(ctx.actor, ctx.movie.id)

    assert :ok = Movies.unmark_watched(ctx.actor, ctx.movie.id)
    assert :ok = Movies.unmark_watched(ctx.actor, ctx.movie.id)
    assert {:ok, %{last_watched_at: nil}} = Movies.fetch_movie(ctx.actor, ctx.movie.id)
    assert {:ok, %{last_watched_at: %DateTime{}}} = Movies.fetch_movie(other, ctx.movie.id)
  end

  test "counts observed plays only and keeps them when unmarked", ctx do
    play_count = fn -> elem(Movies.fetch_movie(ctx.actor, ctx.movie.id), 1).play_count end

    assert :ok = Movies.mark_watched(ctx.actor, ctx.movie.id)
    assert play_count.() == 0
    assert Repo.all(MoviePlaySchema) == []

    assert :ok = Movies.record_watched(ctx.actor, ctx.movie.id, ctx.media_file.id)
    assert :ok = Movies.record_watched(ctx.actor, ctx.movie.id, ctx.media_file.id)
    assert play_count.() == 2

    assert :ok = Movies.mark_watched(ctx.actor, ctx.movie.id)
    assert play_count.() == 2

    assert :ok = Movies.unmark_watched(ctx.actor, ctx.movie.id)

    assert {:ok, %{last_watched_at: nil, play_count: 2}} =
             Movies.fetch_movie(ctx.actor, ctx.movie.id)

    assert :ok = Movies.record_watched(ctx.actor, ctx.movie.id, ctx.media_file.id)
    assert play_count.() == 3
    assert {:ok, %{play_count: 0}} = Movies.fetch_movie(actor("other@example.com"), ctx.movie.id)
  end

  test "recording appends a play at the watched timestamp", ctx do
    at = ~U[2026-01-02 00:00:00.000000Z]
    assert :ok = Repository.record(ctx.actor.id, ctx.movie.id, ctx.media_file.id, at)
    assert :ok = Repository.record(ctx.actor.id, ctx.movie.id, ctx.media_file.id, at)

    assert [%{played_at: ^at}, %{played_at: ^at}] = Repo.all(MoviePlaySchema)
    assert {:ok, {^at, 2}} = Reader.fetch_watched(ctx.actor.id, ctx.movie.id)
  end

  test "the upsert retains the greatest timestamp", ctx do
    later = ~U[2026-01-02 00:00:00.000000Z]
    assert :ok = Repository.mark(ctx.actor.id, ctx.movie.id, later)
    assert :ok = Repository.mark(ctx.actor.id, ctx.movie.id, ~U[2026-01-01 00:00:00.000000Z])
    assert {:ok, {^later, _count}} = Reader.fetch_watched(ctx.actor.id, ctx.movie.id)
  end

  test "unavailable or unrelated files record nothing", ctx do
    other_movie = movie(2)
    unrelated = SeriesFixtures.file(ctx.library.id, "other.mkv")
    identify(unrelated, other_movie)

    assert {:error, :not_found} = Movies.record_watched(ctx.actor, ctx.movie.id, unrelated.id)
    assert {:error, :not_found} = Movies.record_watched(ctx.actor, ctx.movie.id, 99_999_999)

    Repo.update!(Changeset.change(ctx.media_file, availability: :missing))

    assert {:error, :not_found} =
             Movies.record_watched(ctx.actor, ctx.movie.id, ctx.media_file.id)

    assert Repo.all(MovieWatchedSchema) == []
    assert Repo.all(MoviePlaySchema) == []
  end

  test "failed persistence emits a sanitized Movies observation", ctx do
    reference = make_ref()
    owner = self()
    event = [:bolognesa, :movies, :watched, :failed]

    :ok =
      :telemetry.attach(
        reference,
        event,
        fn name, measurements, metadata, _ -> send(owner, {name, measurements, metadata}) end,
        nil
      )

    on_exit(fn -> :telemetry.detach(reference) end)

    assert {:error, :unavailable} =
             RecordWatchedMovie.call(
               ctx.actor,
               ctx.movie.id,
               ctx.media_file.id,
               Reader,
               FailingRepository
             )

    assert_receive {^event, %{count: 1}, metadata}
    assert metadata == %{user_id: ctx.actor.id, file_id: ctx.media_file.id, reason: :unavailable}
  end

  test "state survives a version replacement and cascades with account or movie", ctx do
    assert :ok = Movies.record_watched(ctx.actor, ctx.movie.id, ctx.media_file.id)
    Repo.delete!(ctx.media_file)
    assert {:ok, {%DateTime{}, _count}} = Reader.fetch_watched(ctx.actor.id, ctx.movie.id)

    Repo.delete!(Repo.get!(UserSchema, ctx.actor.id))
    assert Repo.all(MovieWatchedSchema) == []

    other = actor("cascade@example.com")
    assert :ok = Repository.mark(other.id, ctx.movie.id, DateTime.utc_now())
    Repo.delete!(Repo.get!(MovieSchema, ctx.movie.id))
    assert Repo.all(MovieWatchedSchema) == []
  end

  test "the catalog listing reads only the account's watched dates", ctx do
    other = actor("other@example.com")
    unwatched = movie(2)
    assert :ok = Movies.record_watched(ctx.actor, ctx.movie.id, ctx.media_file.id)

    Repo.insert!(%MovieWatchedSchema{
      user_id: other.id,
      movie_id: unwatched.id,
      last_watched_at: DateTime.utc_now()
    })

    assert {:ok, %{last_watched_at: watched_at}} = Movies.fetch_movie(ctx.actor, ctx.movie.id)
    assert {:ok, %{items: items, total: 2}} = Movies.list_movies(ctx.actor, "", 1)

    assert Map.new(items, &{&1.id, &1.last_watched_at}) ==
             %{ctx.movie.id => watched_at, unwatched.id => nil}
  end

  test "lists the three most recently watched movies, newest first", ctx do
    assert {:error, :forbidden} = Movies.list_recent_movies(nil, nil)
    assert {:ok, []} = Movies.list_recent_movies(ctx.actor, nil)

    [second, third, fourth] = for id <- 2..4, do: movie(id)

    for {movie, days_ago} <- [{ctx.movie, 4}, {second, 3}, {third, 1}, {fourth, 2}],
        do: watch(ctx.actor.id, movie, days_ago)

    watch(actor("other@example.com").id, ctx.movie, 0)

    assert recent(ctx.actor, nil) == [third.id, fourth.id, second.id]
  end

  test "filters recent movies by the library of their identified files", ctx do
    elsewhere = movie(2)
    identify(SeriesFixtures.file(SeriesFixtures.library(:movie).id, "other.mkv"), elsewhere)
    watch(ctx.actor.id, ctx.movie, 2)
    watch(ctx.actor.id, elsewhere, 1)

    assert recent(ctx.actor, ctx.library.id) == [ctx.movie.id]
    assert recent(ctx.actor, nil) == [elsewhere.id, ctx.movie.id]
    assert {:error, :invalid_query} = Movies.list_recent_movies(ctx.actor, 0)
  end

  test "a member browses without seeing or removing another account's watched state", ctx do
    member = actor("member@example.com")
    assert :ok = Movies.mark_watched(ctx.actor, ctx.movie.id)

    assert {:ok, %{last_watched_at: nil}} = Movies.fetch_movie(member, ctx.movie.id)
    assert {:ok, %{items: [%{last_watched_at: nil}]}} = Movies.list_movies(member, "", 1)
    assert {:ok, []} = Movies.list_recent_movies(member, nil)
    assert :ok = Movies.unmark_watched(member, ctx.movie.id)
    assert {:ok, %{last_watched_at: %DateTime{}}} = Movies.fetch_movie(ctx.actor, ctx.movie.id)
    assert {:error, :forbidden} = Movies.list_review_items(member, 1)
  end

  defp watch(user_id, movie, days_ago),
    do:
      :ok =
        Repository.mark(user_id, movie.id, DateTime.add(DateTime.utc_now(), -days_ago, :day))

  defp recent(actor, library_id) do
    {:ok, movies} = Movies.list_recent_movies(actor, library_id)
    Enum.map(movies, & &1.id)
  end

  defp actor(email, role \\ "member") do
    user =
      Repo.insert!(%UserSchema{name: "Viewer", email: email, hashed_password: "hash", role: role})

    %AuthenticatedUser{id: user.id, role: String.to_existing_atom(role)}
  end

  defp movie(provider_id) do
    Repo.insert!(
      MovieSchema.changeset(%MovieSchema{}, %{
        provider: :tmdb,
        provider_id: provider_id,
        title: "Movie #{provider_id}"
      })
    )
  end

  defp identify(file, movie) do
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
  end
end
