defmodule BolognesaWeb.Music.Index.LiveTest do
  alias Bolognesa.Music
  alias Bolognesa.MusicFixtures
  alias Ecto.Changeset
  alias Phoenix.LiveViewTest
  use BolognesaWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import Bolognesa.MusicFixtures
  alias Bolognesa.Accounts
  alias Bolognesa.Infrastructure.Persistence.MusicImportSchema
  alias Bolognesa.Repo

  setup do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "music@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("music@example.com", "correct horse battery staple")
    %{token: token}
  end

  test "the only music library is marked without a library in the URL", %{
    conn: conn,
    token: token
  } do
    fixture = refresh_fixture(tags: %{"album" => "Record", "artist" => "Ensemble"})
    {:ok, view, _} = live(init_test_session(conn, user_token: token), "/music")
    assert has_element?(view, "#nav-library-#{fixture.library.id}[aria-current='page']")
  end

  test "last listened entry updates from account activity and opens the scoped album", %{
    conn: conn,
    token: token
  } do
    fixture =
      refresh_fixture(tags: %{"album" => "Record", "artist" => "Ensemble", "date" => "2024"})

    %{rows: [[user_id]]} =
      Repo.query!("SELECT id FROM accounts_users WHERE email = $1", ["music@example.com"])

    {:ok, view, _} =
      live(init_test_session(conn, user_token: token), "/music?library_id=#{fixture.library.id}")

    render_async(view)

    assert has_element?(
             view,
             "#music-last-listened-empty",
             "Todavía no has escuchado ningún álbum."
           )

    Repo.query!(
      "INSERT INTO music_plays (user_id, track_id, played_at) VALUES ($1, $2, $3)",
      [user_id, fixture.track.id, ~U[2026-10-28 14:00:00Z]]
    )

    view
    |> element("#music-screen")
    |> render_hook("listening-activity", %{"track_id" => fixture.track.id})

    refute has_element?(view, "#music-loading")
    render_async(view)
    assert has_element?(view, "#music-last-listened", "Últimos discos escuchados")

    assert has_element?(
             view,
             "#recent-album-#{fixture.track.album_id}",
             "Record"
           )

    assert has_element?(
             view,
             "#recent-album-#{fixture.track.album_id}",
             "Ensemble"
           )

    assert has_element?(
             view,
             "#music-last-listened time[datetime='2026-10-28T14:00:00.000000Z']",
             "28 oct 2026"
           )

    refute has_element?(view, "#recent-continue-#{fixture.track.album_id}")

    assert has_element?(
             view,
             "#recent-play-#{fixture.track.album_id}[data-music-action=album]",
             "Reproducir de nuevo"
           )

    assert has_element?(view, "#recent-play-#{fixture.track.album_id} .hero-play-solid")

    view
    |> element("#recent-album-#{fixture.track.album_id} .recent-album-open")
    |> render_click()

    assert_patch(
      view,
      "/music?album_id=#{fixture.track.album_id}&library_id=#{fixture.library.id}&view=album"
    )

    render_async(view)
    assert has_element?(view, "#music-heading", "Record")
    assert has_element?(view, ".music-album-artist", "Ensemble")
    assert has_element?(view, ".music-album-year", "2024")

    assert has_element?(
             view,
             ".music-album-heading .music-art[aria-hidden=true][data-tone] .music-art-title",
             "Record"
           )

    refute has_element?(view, "#music-last-listened")
  end

  test "recent playback targets the last heard track without opening the album", %{
    conn: conn,
    token: token
  } do
    fixture = refresh_fixture(tags: %{"album" => "Record", "track" => "1"})

    second =
      music_fixture(
        relative_path: "album/second.mp3",
        tags: %{"album" => "Record", "track" => "2"}
      )

    Repo.update!(Changeset.change(second.file, library_id: fixture.library.id))
    :ok = Music.refresh_track(second.file.id, 1)
    {:ok, actor} = Accounts.fetch_authenticated_admin()
    :ok = Music.record_listening(actor, fixture.track.id, fixture.file.id)

    {:ok, view, _} =
      live(init_test_session(conn, user_token: token), "/music?library_id=#{fixture.library.id}")

    render_async(view)
    refute has_element?(view, "#refresh-music")

    assert has_element?(
             view,
             "#recent-play-#{fixture.track.album_id}[data-music-action=album]",
             "Reproducir de nuevo"
           )

    selector = "#recent-continue-#{fixture.track.album_id}"

    assert has_element?(
             view,
             "#{selector}[data-music-action=resume-album][data-track-id='#{fixture.track.id}'][data-file-id='#{fixture.file.id}']",
             "Continuar"
           )

    refute has_element?(view, "#recent-album-#{fixture.track.album_id} [data-open-album]")

    view
    |> element("#recent-album-#{fixture.track.album_id} .recent-album-open")
    |> render_click()

    assert_patch(
      view,
      "/music?album_id=#{fixture.track.album_id}&library_id=#{fixture.library.id}&view=album"
    )

    render_async(view)
    assert has_element?(view, "#music-heading", "Record")
    refute has_element?(view, "#music-last-listened")
    Repo.update!(Changeset.change(fixture.file, availability: :missing))
    view |> element("#music-home-link") |> render_click()
    render_async(view)
    assert has_element?(view, "#{selector}[disabled]")
    assert has_element?(view, "#recent-album-#{fixture.track.album_id}", "ya no está disponible")
  end

  test "last listened is translated and hidden while searching or browsing an artist", %{
    conn: conn,
    token: token
  } do
    fixture = refresh_fixture(tags: %{"album" => "Record", "artist" => "Ensemble"})
    Repo.query!("UPDATE accounts_users SET locale = 'en' WHERE email = $1", ["music@example.com"])
    {:ok, view, _} = live(init_test_session(conn, user_token: token), "/music")
    render_async(view)
    assert has_element?(view, "#music-last-listened", "Recently listened albums")

    assert has_element?(
             view,
             "#music-last-listened-empty",
             "You haven't listened to any albums yet."
           )

    view |> element("#music-artists-link") |> render_click()
    render_async(view)
    refute has_element?(view, "#music-last-listened")
    view |> form("#music-search", search: %{query: "Ensemble"}) |> render_change()
    render_async(view)
    refute has_element?(view, "#music-last-listened")
    view |> form("#music-search", search: %{query: ""}) |> render_change()
    render_async(view)
    view |> element("#artist-#{fixture.track.artist_id}") |> render_click()
    render_async(view)
    assert has_element?(view, ".music-artist-heading .music-art-artist .music-art-initials")
    refute has_element?(view, "#music-last-listened")
    view |> element("#music-home-link") |> render_click()
    render_async(view)
    assert has_element?(view, "#music-last-listened")
  end

  test "opens Music home by default and allows switching to songs", %{
    conn: conn,
    token: token
  } do
    fixture = refresh_fixture(tags: %{"title" => "Sample Song", "artist" => "Sample Artist"})

    {:ok, view, _} =
      live(init_test_session(conn, user_token: token), "/music?library_id=#{fixture.library.id}")

    render_async(view)
    assert has_element?(view, "#music-home-link[aria-current=page]")
    refute has_element?(view, "#music-explore")
    assert has_element?(view, "#music-last-listened-empty")
    assert has_element?(view, "#music-artists-link")
    assert has_element?(view, "#music-albums-link")
    refute has_element?(view, "#music-search")
    view |> element("#music-songs-link") |> render_click()
    render_async(view)
    assert has_element?(view, "#music-songs-link[aria-current=page]")
    assert has_element?(view, "#music-tracks", "Sample Song")
  end

  test "a page past the end offers Previous without claiming the library is empty", %{
    conn: conn,
    token: token
  } do
    fixture = refresh_fixture(tags: %{"artist" => "Ensemble", "album" => "First"})
    route = "/music?library_id=#{fixture.library.id}&view=artists&page=9"
    {:ok, view, _} = live(init_test_session(conn, user_token: token), route)
    render_async(view)

    refute has_element?(view, "#music-empty")
    assert has_element?(view, "#music-previous[href*='page=8']")
    refute has_element?(view, "#music-next")
  end

  test "typing filters songs and clearing restores them within the selected library", %{
    conn: conn,
    token: token
  } do
    fixture = refresh_fixture(tags: %{"title" => "Sample Song"})
    route = "/music?library_id=#{fixture.library.id}&view=tracks"
    {:ok, view, _} = live(init_test_session(conn, user_token: token), route)
    render_async(view)

    view |> form("#music-search", search: %{query: "Unknown"}) |> render_change()
    assert_patch(view, "/music?library_id=#{fixture.library.id}&query=Unknown&view=tracks")
    render_async(view)
    assert has_element?(view, "#music-empty")
    refute has_element?(view, "#tracks-#{fixture.file.id}")

    view |> form("#music-search", search: %{query: "S"}) |> render_change()
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "Sample Song")

    view |> form("#music-search", search: %{query: ""}) |> render_change()
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "Sample Song")
  end

  test "lists tagged tracks with authorized client actions", %{conn: conn, token: token} do
    fixture = refresh_fixture(tags: %{"title" => "Sample Song", "artist" => "Sample Artist"})

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{fixture.library.id}&view=tracks"
      )

    render_async(view)
    assert has_element?(view, "#music-screen[phx-hook=AudioPlayer]")
    assert has_element?(view, "#music-tracks", "Sample Song")
    assert has_element?(view, "#music-tracks", "Sample Artist")

    assert has_element?(
             view,
             "#play-track-#{fixture.track.id}[data-music-action=track][data-track-id='#{fixture.track.id}'][data-file-id='#{fixture.file.id}']"
           )

    assert has_element?(view, "#tracks-#{fixture.file.id}[data-state=ready]")
    refute has_element?(view, "#music-screen button[phx-click=play]")

    view
    |> element("#tracks-#{fixture.file.id} a.music-catalog-link", "Sample Artist")
    |> render_click()

    assert_patch(
      view,
      "/music?artist_id=#{fixture.track.artist_id}&library_id=#{fixture.library.id}&view=albums"
    )
  end

  test "the track menu goes to the artist and, outside an album, to the album", %{
    conn: conn,
    token: token
  } do
    fixture =
      refresh_fixture(
        tags: %{"title" => "Sample Song", "artist" => "Sample Artist", "album" => "Sample Album"}
      )

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{fixture.library.id}&view=tracks"
      )

    render_async(view)

    view |> element("#tracks-#{fixture.file.id} a", "Ir al álbum") |> render_click()

    assert_patch(
      view,
      "/music?album_id=#{fixture.track.album_id}&library_id=#{fixture.library.id}&view=album"
    )

    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id} a", "Ir al artista")
    refute has_element?(view, "#tracks-#{fixture.file.id} a", "Ir al álbum")

    view |> element("#tracks-#{fixture.file.id} a", "Ir al artista") |> render_click()

    assert_patch(
      view,
      "/music?artist_id=#{fixture.track.artist_id}&library_id=#{fixture.library.id}&view=albums"
    )
  end

  test "shows each track's last played date in songs and album views", %{conn: conn, token: token} do
    fixture = refresh_fixture(tags: %{"title" => "Opening", "album" => "Record"})

    %{rows: [[user_id]]} =
      Repo.query!("SELECT id FROM accounts_users WHERE email = $1", ["music@example.com"])

    %{rows: [[other_id]]} =
      Repo.query!("""
      INSERT INTO accounts_users (name, email, role, hashed_password, locale, inserted_at, updated_at)
      VALUES ('Other', 'other@example.com', 'member', 'unused', 'en', now(), now()) RETURNING id
      """)

    Repo.query!(
      "INSERT INTO music_plays (user_id, track_id, played_at) VALUES ($1, $2, $3)",
      [other_id, fixture.track.id, ~U[2025-01-01 00:00:00Z]]
    )

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{fixture.library.id}&view=tracks"
      )

    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "Nunca reproducida")

    Repo.query!(
      "INSERT INTO music_plays (user_id, track_id, played_at) VALUES ($1, $2, $3)",
      [user_id, fixture.track.id, ~U[2026-10-28 14:00:00Z]]
    )

    render_hook(view, "refresh", %{})
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "28 oct 2026")
    refute has_element?(view, "#tracks-#{fixture.file.id}", "UTC")

    {:ok, album, _} =
      live(
        init_test_session(build_conn(), user_token: token),
        "/music?library_id=#{fixture.library.id}&view=album&album_id=#{fixture.track.album_id}"
      )

    render_async(album)
    assert has_element?(album, "#tracks-#{fixture.file.id}", "28 oct 2026")
  end

  test "shows a track's play count and nothing when it is 0", %{conn: conn, token: token} do
    fixture = refresh_fixture(tags: %{"title" => "Opening", "album" => "Record"})

    %{rows: [[user_id]]} =
      Repo.query!("SELECT id FROM accounts_users WHERE email = $1", ["music@example.com"])

    play = fn date ->
      Repo.query!(
        "INSERT INTO music_plays (user_id, track_id, played_at) VALUES ($1, $2, $3)",
        [user_id, fixture.track.id, date]
      )
    end

    path = "/music?library_id=#{fixture.library.id}&view=tracks"
    {:ok, view, _} = live(init_test_session(conn, user_token: token), path)
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "Nunca reproducida")
    refute has_element?(view, "#tracks-#{fixture.file.id}", ~r/\d+ reproducci/)

    play.(~U[2026-10-26 14:00:00Z])
    render_hook(view, "refresh", %{})
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "1 reproducción")

    play.(~U[2026-10-28 14:00:00Z])
    play.(~U[2026-10-27 14:00:00Z])
    render_hook(view, "refresh", %{})
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "28 oct 2026")
    assert has_element?(view, "#tracks-#{fixture.file.id}", "3 reproducciones")
    assert has_element?(view, "#tracks-#{fixture.file.id} .music-stat .hero-clock-micro")
    assert has_element?(view, "#tracks-#{fixture.file.id} .music-stat .hero-play-micro")
  end

  test "updates a played track without hiding the album list", %{conn: conn, token: token} do
    fixture = refresh_fixture(tags: %{"title" => "Opening", "album" => "Record"})

    second =
      music_fixture(
        relative_path: "album/second.mp3",
        tags: %{"title" => "Second", "album" => "Record"}
      )

    Repo.update!(Changeset.change(second.file, library_id: fixture.library.id))
    :ok = Music.refresh_track(second.file.id, 1)

    %{rows: [[user_id]]} =
      Repo.query!("SELECT id FROM accounts_users WHERE email = $1", ["music@example.com"])

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{fixture.library.id}&view=album&album_id=#{fixture.track.album_id}"
      )

    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "Nunca reproducida")

    initial_order = Regex.scan(~r/id="(tracks-\d+)"/, render(view), capture: :all_but_first)

    assert length(initial_order) == 2

    Repo.query!(
      "INSERT INTO music_plays (user_id, track_id, played_at) VALUES ($1, $2, $3)",
      [user_id, fixture.track.id, ~U[2026-10-28 14:00:00Z]]
    )

    view
    |> element("#music-screen")
    |> render_hook("listening-activity", %{"track_id" => fixture.track.id})

    refute has_element?(view, "#music-loading")
    assert has_element?(view, "#tracks-#{fixture.file.id}")
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "28 oct 2026")

    assert initial_order ==
             Regex.scan(~r/id="(tracks-\d+)"/, render(view), capture: :all_but_first)

    other = refresh_fixture(tags: %{"title" => "Other", "album" => "Different"})

    view
    |> element("#music-screen")
    |> render_hook("listening-activity", %{"track_id" => other.track.id})

    render_async(view)
    refute has_element?(view, "#tracks-#{other.file.id}")
  end

  test "keeps a listening update received while the track list loads", %{conn: conn, token: token} do
    fixture = refresh_fixture(tags: %{"title" => "Opening", "album" => "Record"})

    %{rows: [[user_id]]} =
      Repo.query!("SELECT id FROM accounts_users WHERE email = $1", ["music@example.com"])

    library_id = fixture.library.id
    block_next_track_read(library_id)

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{library_id}&view=album&album_id=#{fixture.track.album_id}"
      )

    assert_receive {:track_page_read, reader}, 5_000

    Repo.query!(
      "INSERT INTO music_plays (user_id, track_id, played_at) VALUES ($1, $2, $3)",
      [user_id, fixture.track.id, ~U[2026-10-28 14:00:00Z]]
    )

    view
    |> element("#music-screen")
    |> render_hook("listening-activity", %{"track_id" => fixture.track.id})

    send(reader, :continue)
    render_async(view, 5_000)
    render_async(view, 5_000)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "28 oct 2026")
  end

  test "navigating away cancels the superseded track page read", %{conn: conn, token: token} do
    fixture = refresh_fixture(tags: %{"title" => "Opening"})
    library_id = fixture.library.id
    block_next_track_read(library_id)

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{library_id}&view=tracks"
      )

    assert_receive {:track_page_read, reader}, 5_000
    monitor = Process.monitor(reader)
    render_patch(view, "/music?library_id=#{library_id}&view=tracks&query=Open")
    assert_receive {:DOWN, ^monitor, :process, ^reader, {:shutdown, :cancel}}
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "Opening")

    block_next_track_read(library_id)
    render_patch(view, "/music?library_id=#{library_id}&view=tracks&query=Ope")
    assert_receive {:track_page_read, reader}, 5_000
    monitor = Process.monitor(reader)
    render_patch(view, "/music?library_id=#{library_id}")
    assert_receive {:DOWN, ^monitor, :process, ^reader, {:shutdown, :cancel}}
    render_async(view)
    assert has_element?(view, "#music-home-link[aria-current=page]")
  end

  test "a new page load cancels pending listening refreshes of the previous page", %{
    conn: conn,
    token: token
  } do
    fixture = refresh_fixture(tags: %{"title" => "Opening"})
    library_id = fixture.library.id

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{library_id}&view=tracks"
      )

    render_async(view)
    block_next_track_read(library_id)

    view
    |> element("#music-screen")
    |> render_hook("listening-activity", %{"track_id" => fixture.track.id})

    assert_receive {:track_page_read, reader}, 5_000
    monitor = Process.monitor(reader)
    render_patch(view, "/music?library_id=#{library_id}&view=tracks&query=Open")
    assert_receive {:DOWN, ^monitor, :process, ^reader, {:shutdown, :cancel}}
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "Opening")
  end

  test "offers the album download only when the album has a ready track", %{
    conn: conn,
    token: token
  } do
    ready = refresh_fixture(tags: %{"album" => "Record"})
    session = init_test_session(conn, user_token: token)
    album_id = ready.track.album_id
    path = "/music?library_id=#{ready.library.id}&view=album&album_id=#{album_id}"

    {:ok, view, _} = live(session, path)
    render_async(view)

    assert has_element?(
             view,
             "#download-album[download][href='/music/albums/#{album_id}/download?library_id=#{ready.library.id}']"
           )

    Repo.update!(Changeset.change(ready.file, revision: 2))
    {:ok, view, _} = live(session, path)
    render_async(view)
    assert has_element?(view, "#play-album")
    refute has_element?(view, "#download-album")
  end

  test "translates the never played state to English", %{conn: conn, token: token} do
    fixture = refresh_fixture()
    Repo.query!("UPDATE accounts_users SET locale = 'en' WHERE email = $1", ["music@example.com"])
    {:ok, view, _} = live(init_test_session(conn, user_token: token), "/music?view=tracks")
    render_async(view)
    assert has_element?(view, "#tracks-#{fixture.file.id}", "Never played")
  end

  test "cross-type library selection redirects and empty music libraries remain selectable", %{
    conn: conn,
    token: token
  } do
    fixture = music_fixture(availability: :missing)

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{fixture.library.id}&view=artists"
      )

    render_async(view)
    assert has_element?(view, "#music-empty")
    assert has_element?(view, "a[href='/music?library_id=#{fixture.library.id}']")

    assert {:error, {:live_redirect, %{to: "/libraries"}}} =
             live(
               init_test_session(conn, user_token: token),
               "/movies?library_id=#{fixture.library.id}"
             )
  end

  test "processing, inspection failure and changed-source feedback remain distinct", %{
    conn: conn,
    token: token
  } do
    pending = music_fixture(inspection_state: :pending)
    failed = music_fixture(inspection_state: :failed)
    ready = refresh_fixture()
    {:ok, view, _} = live(init_test_session(conn, user_token: token), "/music?view=tracks")
    render_async(view)
    assert has_element?(view, "#tracks-#{pending.file.id}[data-state=pending]")
    assert has_element?(view, "#tracks-#{failed.file.id}[data-state=inspection_failed]")
    Repo.update!(Changeset.change(ready.file, revision: 2))
    assert has_element?(view, "#play-track-#{ready.track.id}[data-music-action=track]")

    assert has_element?(
             view,
             "a[download][href='/music/tracks/#{ready.track.id}/media/#{ready.file.id}?download=1']"
           )
  end

  test "only the administrator is offered import retry and reinspection", %{
    conn: conn,
    token: token
  } do
    inspection_failed = music_fixture(inspection_state: :failed)
    import_failed = music_fixture(relative_path: "album/broken.mp3")

    Repo.insert!(%MusicImportSchema{
      media_file_id: import_failed.file.id,
      observed_revision: 1,
      inspection_token: import_failed.inspection.token,
      state: :failed,
      failure_reason: :attempts_exhausted
    })

    retry = "#tracks-#{import_failed.file.id} [phx-click=retry-import]"
    reinspect = "#tracks-#{inspection_failed.file.id} a[href='/libraries']"

    {:ok, view, _} = live(init_test_session(conn, user_token: token), "/music?view=tracks")
    render_async(view)
    assert has_element?(view, retry)
    assert has_element?(view, reinspect)

    {:ok, member_view, _} = live(log_in_member(conn, token), "/music?view=tracks")
    render_async(member_view)
    assert has_element?(member_view, "#tracks-#{import_failed.file.id}[data-state=import_failed]")
    refute has_element?(member_view, retry)
    refute has_element?(member_view, reinspect)
  end

  test "only the administrator is told to scan when music results are empty", %{
    conn: conn,
    token: token
  } do
    {:ok, view, _} = live(init_test_session(conn, user_token: token), "/music?view=tracks")
    render_async(view)
    assert has_element?(view, "#music-empty", "escanea tu biblioteca de música")

    member = log_in_member(conn, token)
    {:ok, member_view, _} = live(member, "/music?view=tracks")
    render_async(member_view)
    assert has_element?(member_view, "#music-empty", "Todavía no hay música aquí.")
    refute has_element?(member_view, "#music-empty", "escanea")

    {:ok, searched, _} = live(member, "/music?view=tracks&query=Unknown")
    render_async(searched)
    assert has_element?(searched, "#music-empty", "No hay resultados. Prueba otra búsqueda.")
    refute has_element?(searched, "#music-empty", "escanea")
  end

  test "browse artist albums and expose an album play command", %{conn: conn, token: token} do
    f =
      refresh_fixture(
        tags: %{"artist" => "Ensemble", "album" => "First", "title" => "Opening", "track" => "1"}
      )

    second =
      music_fixture(
        relative_path: "album/second.mp3",
        tags: %{"artist" => "Ensemble", "album" => "First", "title" => "Finale", "track" => "2"}
      )

    Repo.update!(Changeset.change(second.file, library_id: f.library.id))
    :ok = Music.refresh_track(second.file.id, 1)

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{f.library.id}&view=artists"
      )

    render_async(view)
    view |> element("#artist-#{f.track.artist_id}") |> render_click()
    render_async(view)
    assert has_element?(view, "#album-#{f.track.album_id}", "First")
    view |> element("#album-#{f.track.album_id}") |> render_click()
    render_async(view)
    assert has_element?(view, "#music-tracks", "Finale")

    assert has_element?(
             view,
             "#play-album[data-music-action=album][data-album-id='#{f.track.album_id}']"
           )
  end

  test "unavailable album entries stay visible while track controls remain client-side", %{
    conn: conn,
    token: token
  } do
    f =
      refresh_fixture(
        tags: %{
          "artist" => "Ensemble",
          "album" => "First",
          "title" => "Unavailable",
          "track" => "1"
        }
      )

    second =
      music_fixture(
        relative_path: "album/second.mp3",
        tags: %{
          "artist" => "Ensemble",
          "album" => "First",
          "title" => "Available",
          "track" => "2"
        }
      )

    Repo.update!(Changeset.change(second.file, library_id: f.library.id))
    :ok = Music.refresh_track(second.file.id, 1)
    Repo.update!(Changeset.change(f.file, revision: 2))

    {:ok, view, _} =
      live(
        init_test_session(conn, user_token: token),
        "/music?library_id=#{f.library.id}&view=album&album_id=#{f.track.album_id}"
      )

    render_async(view)
    assert has_element?(view, "#play-album[data-music-action=album]")
    assert has_element?(view, "#tracks-#{f.file.id}[data-state=pending]")

    assert has_element?(
             view,
             "#tracks-#{second.file.id} .music-track-play[data-music-action=track]"
           )
  end

  # Parks the next track page read inside its task until the test sends :continue.
  defp block_next_track_read(library_id) do
    handler = {__MODULE__, make_ref()}
    parent = self()

    :ok =
      :telemetry.attach(
        handler,
        [:bolognesa, :repo, :query],
        fn _, _, metadata, _ ->
          query = metadata.query

          # The page read is the only one joining plays with a LIMIT; the album total has none.
          if String.contains?(query, "music_plays") and String.contains?(query, "LIMIT") and
               library_id in metadata.params do
            :telemetry.detach(handler)
            send(parent, {:track_page_read, self()})

            receive do
              :continue -> :ok
            after
              10_000 -> :ok
            end
          end
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end
end
