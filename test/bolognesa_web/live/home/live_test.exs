defmodule BolognesaWeb.Home.LiveTest do
  alias Phoenix.LiveViewTest
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Bolognesa.Accounts
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.MusicFixtures
  alias Bolognesa.Repo
  alias Bolognesa.Series.Domain.ValueObjects.Entry
  alias Bolognesa.Series.Infrastructure.Repositories.EctoWatchedEntriesRepository, as: Repository
  alias Bolognesa.SeriesFixtures
  alias BolognesaWeb.Home.Components.Shelf

  setup do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "ada@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("ada@example.com", "correct horse battery staple")
    %{token: token}
  end

  test "a verified administrator sees their identity and a logout form", %{
    conn: conn,
    token: token
  } do
    conn = init_test_session(conn, user_token: token)
    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, "#home-screen")
    assert has_element?(view, "#home-welcome", "Ada")
    assert has_element?(view, "#home-libraries-link[href='/libraries']")
    assert has_element?(view, "#logout-button")
    assert has_element?(view, "#logout-form[action='/logout']")
    assert has_element?(view, "#logout-form input[name='_method'][value='delete']")
    assert has_element?(view, "#logout-form input[name='_csrf_token']")
  end

  test "an anonymous visitor cannot mount Inicio", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/login"}}} = live(conn, ~p"/")
  end

  test "a revoked token cannot mount Inicio", %{conn: conn, token: token} do
    assert :ok = Accounts.end_session(token)
    conn = init_test_session(conn, user_token: token)
    assert {:error, {:redirect, %{to: "/login"}}} = live(conn, ~p"/")
  end

  defp library(type, name),
    do:
      Repo.insert!(%LibrarySchema{
        name: name,
        path: "/synthetic/#{System.unique_integer([:positive])}",
        content_type: type
      })

  defp logged_in(conn, token), do: init_test_session(conn, user_token: token)

  test "without libraries the welcome panel stays and the account footer is discreet", ctx do
    {:ok, view, _html} = live(logged_in(ctx.conn, ctx.token), ~p"/")
    assert has_element?(view, "#home-libraries-link")
    assert has_element?(view, "#home-movies-link")
    refute has_element?(view, "[id^='home-shelf-']")
    assert has_element?(view, "#logout-button")
  end

  test "each library gets a shelf titled with its name and linking to its section", ctx do
    movies = library(:movie, "Cine")
    series = library(:series, "Series de casa")
    music = library(:music, "Discos")

    {:ok, view, _html} = live(logged_in(ctx.conn, ctx.token), ~p"/")
    render_async(view)

    assert has_element?(view, "#home-shelf-#{movies.id}-title", "Cine")
    assert has_element?(view, "#home-shelf-#{series.id}-title", "Series de casa")
    assert has_element?(view, "#home-shelf-#{music.id}-title", "Discos")

    assert has_element?(
             view,
             "#home-shelf-#{movies.id}-all[href='/movies?library_id=#{movies.id}']"
           )

    assert has_element?(
             view,
             "#home-shelf-#{series.id}-all[href='/series?library_id=#{series.id}']"
           )

    assert has_element?(
             view,
             "#home-shelf-#{music.id}-all[href='/music?library_id=#{music.id}']"
           )

    assert has_element?(view, "#home-shelf-#{movies.id}-subtitle", "Vistas recientemente")
    assert has_element?(view, "#home-shelf-#{series.id}-subtitle", "Seguir viendo")
    assert has_element?(view, "#home-shelf-#{music.id}-subtitle", "Últimos discos escuchados")

    assert has_element?(view, "#home-shelf-#{movies.id}-empty")
    assert has_element?(view, "#home-shelf-#{series.id}-empty")
    assert has_element?(view, "#home-shelf-#{music.id}-empty")
  end

  test "a series shelf links straight to the next episode", ctx do
    library = library(:series, "Series de casa")
    file = SeriesFixtures.file(library.id, "Serie S01E01E02.mp4")
    [first, second] = SeriesFixtures.identify(file, 1, [1, 2]).episode_ids
    {:ok, actor} = Accounts.fetch_authenticated_user(ctx.token)

    :ok =
      Repository.mark(actor.id, [%Entry{episode_id: first, part_number: nil}], DateTime.utc_now())

    {:ok, view, _html} = live(logged_in(ctx.conn, ctx.token), ~p"/")
    render_async(view)

    assert has_element?(
             view,
             "#home-shelf-#{library.id} a[href^='/episodes/#{second}?library_id=#{library.id}']",
             "Continuar T1·E2"
           )

    refute has_element?(view, "#home-shelf-#{library.id}-empty")
  end

  test "a music shelf opens the album from the home page and keeps the play buttons", ctx do
    fixture = MusicFixtures.refresh_fixture(tags: %{"album" => "Record", "artist" => "Ensemble"})
    {:ok, actor} = Accounts.fetch_authenticated_user(ctx.token)
    album_id = fixture.track.album_id

    Repo.query!(
      "INSERT INTO music_listening_activity (user_id, track_id, last_played_at) VALUES ($1, $2, $3)",
      [actor.id, fixture.track.id, ~U[2026-10-28 14:00:00Z]]
    )

    {:ok, view, _html} = live(logged_in(ctx.conn, ctx.token), ~p"/")
    render_async(view)

    assert has_element?(view, "#home-shelf-#{fixture.library.id}-music[phx-hook=MusicActions]")
    assert has_element?(view, "#recent-album-#{album_id}", "Record")

    assert has_element?(
             view,
             "#recent-album-#{album_id} a.recent-album-open[data-phx-link=redirect][href*='album_id=#{album_id}'][href*='view=album']"
           )

    assert has_element?(view, "#recent-play-#{album_id}[data-music-action=album]")
  end

  test "a failed shelf offers a retry for its own library" do
    library = %{id: 7, name: "Cine", content_type: :movie}
    html = render_component(&Shelf.shelf/1, library: library, shelf: %{status: :error, items: []})
    assert html =~ ~s(id="home-shelf-7-error")
    assert html =~ "retry-recent"
  end
end
