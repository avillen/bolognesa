defmodule Bolognesa.Playback.PlaybackPositionsTest do
  use Bolognesa.DataCase, async: true
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Infrastructure.Persistence.PlaybackPositionSchema
  alias Bolognesa.Infrastructure.Persistence.UserSchema
  alias Bolognesa.MovieIdentificationFixtures
  alias Bolognesa.Movies
  alias Bolognesa.Playback
  alias Bolognesa.Playback.Infrastructure.Repositories.EctoPositionRepository
  alias Bolognesa.SeriesFixtures
  alias Ecto.UUID

  setup do
    actor = actor("viewer@example.com")
    library = SeriesFixtures.library(:movie)
    movie = movie(1)
    file = SeriesFixtures.file(library.id, "movie.mkv")
    identify(file, movie)
    %{actor: actor, library: library, movie: movie, media_file: file}
  end

  test "keeps one position per account and file, replaced by each save", ctx do
    ref = {:movie, ctx.movie.id}
    other = actor("other@example.com")

    assert {:ok, nil} = Playback.fetch_position(ctx.actor, ctx.media_file.id)
    assert :ok = Playback.save_position(ctx.actor, ref, ctx.media_file.id, 600_000)
    assert :ok = Playback.save_position(ctx.actor, ref, ctx.media_file.id, 900_000)
    assert :ok = Playback.save_position(other, ref, ctx.media_file.id, 120_000)

    assert {:ok, 900_000} = Playback.fetch_position(ctx.actor, ctx.media_file.id)
    assert {:ok, 120_000} = Playback.fetch_position(other, ctx.media_file.id)
    assert Repo.aggregate(PlaybackPositionSchema, :count) == 2
  end

  test "ignores positions in the first 30 seconds", ctx do
    ref = {:movie, ctx.movie.id}
    assert :ok = Playback.save_position(ctx.actor, ref, ctx.media_file.id, 29_999)
    assert {:ok, nil} = Playback.fetch_position(ctx.actor, ctx.media_file.id)
    assert :ok = Playback.save_position(ctx.actor, ref, ctx.media_file.id, 30_000)
    assert {:ok, 30_000} = Playback.fetch_position(ctx.actor, ctx.media_file.id)
  end

  test "saves only files the account can play as that content", ctx do
    unrelated = SeriesFixtures.file(ctx.library.id, "other.mkv")
    identify(unrelated, movie(2))
    ref = {:movie, ctx.movie.id}

    assert {:error, :forbidden} = Playback.save_position(nil, ref, ctx.media_file.id, 60_000)
    assert {:error, :forbidden} = Playback.fetch_position(nil, ctx.media_file.id)
    assert {:error, :not_found} = Playback.save_position(ctx.actor, ref, unrelated.id, 60_000)

    episode = {:episode, ctx.movie.id}

    assert {:error, :not_found} =
             Playback.save_position(ctx.actor, episode, ctx.media_file.id, 60_000)

    assert Repo.all(PlaybackPositionSchema) == []
  end

  test "recording the movie as watched clears the position in the played file", ctx do
    ref = {:movie, ctx.movie.id}
    other = actor("other@example.com")
    :ok = Playback.save_position(ctx.actor, ref, ctx.media_file.id, 600_000)
    :ok = Playback.save_position(other, ref, ctx.media_file.id, 600_000)

    assert :ok = Movies.record_watched(ctx.actor, ctx.movie.id, ctx.media_file.id)
    assert {:ok, nil} = Playback.fetch_position(ctx.actor, ctx.media_file.id)
    assert {:ok, 600_000} = Playback.fetch_position(other, ctx.media_file.id)
  end

  test "clearing requires the caller's transaction", ctx do
    assert_raise ArgumentError, fn ->
      Playback.clear_position_in_transaction!(Repo, ctx.actor.id, ctx.media_file.id)
    end
  end

  test "deleting the account or the file deletes its positions", ctx do
    ref = {:movie, ctx.movie.id}
    other = actor("other@example.com")
    :ok = EctoPositionRepository.save(ctx.actor.id, ctx.media_file.id, 60_000, DateTime.utc_now())
    :ok = Playback.save_position(other, ref, ctx.media_file.id, 60_000)

    Repo.delete!(Repo.get!(UserSchema, ctx.actor.id))
    assert [%{user_id: user_id}] = Repo.all(PlaybackPositionSchema)
    assert user_id == other.id

    Repo.delete!(ctx.media_file)
    assert Repo.all(PlaybackPositionSchema) == []
  end

  defp actor(email) do
    attrs = %{name: "Viewer", email: email, hashed_password: "hash", role: "member"}
    user = Repo.insert!(struct(UserSchema, attrs))

    %AuthenticatedUser{id: user.id, role: :member}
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
