defmodule BolognesaWeb.MediaControllerTest do
  alias Bolognesa.MovieIdentificationFixtures
  alias Ecto.UUID
  use BolognesaWeb.ConnCase, async: false

  import Ecto.Query

  alias Bolognesa.Accounts
  alias Bolognesa.Infrastructure.LocalSourcePath
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Infrastructure.Persistence.SidecarSubtitleSchema
  alias Bolognesa.Infrastructure.Persistence.SubtitleTrackSchema
  alias Bolognesa.Playback
  alias Bolognesa.PlaybackNegotiationFixtures
  alias Bolognesa.Repo
  alias Bolognesa.SeriesFixtures

  setup do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "media@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("media@example.com", "correct horse battery staple")

    base = hd(Application.fetch_env!(:bolognesa, :library_roots))
    directory = Path.join(base, "media-http-#{System.unique_integer([:positive])}")
    File.mkdir_p!(directory)
    on_exit(fn -> File.rm_rf!(directory) end)
    {:ok, physical} = LocalSourcePath.canonical_directory(directory)
    physical_file = Path.join(physical, "film.mp4")
    File.write!(physical_file, "abcdefgh")
    {:ok, stat} = File.lstat(physical_file, time: :posix)
    {:ok, modified_at} = DateTime.from_unix(stat.mtime * 1_000_000, :microsecond)

    movie =
      Repo.insert!(movie_changeset(%{provider: :tmdb, provider_id: 802, title: "Film"}))

    library =
      Repo.insert!(LibrarySchema.changeset(%LibrarySchema{}, %{name: "Media", path: physical}))

    file =
      Repo.insert!(
        MediaFileSchema.changeset(%MediaFileSchema{}, %{
          library_id: library.id,
          relative_path: "film.mp4",
          size_bytes: 8,
          modified_at: modified_at,
          last_seen_generation: UUID.generate()
        })
      )

    identification =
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

    {:ok,
     token: token,
     movie: movie,
     media_file: file,
     identification: identification,
     physical_file: physical_file}
  end

  test "serves full content and one valid range with private headers", %{
    conn: conn,
    token: token,
    movie: movie,
    media_file: file
  } do
    path = ~p"/movies/#{movie.id}/media/#{file.id}"

    full =
      conn
      |> init_test_session(user_token: token)
      |> put_req_header("accept", "video/mp4")
      |> get(path)

    assert response(full, 200) == "abcdefgh"
    assert get_resp_header(full, "accept-ranges") == ["bytes"]
    assert get_resp_header(full, "cache-control") == ["private, no-store"]
    assert get_resp_header(full, "content-type") == ["video/mp4"]

    ranged =
      conn
      |> init_test_session(user_token: token)
      |> put_req_header("range", "bytes=2-4")
      |> get(path)

    assert response(ranged, 206) == "cde"
    assert get_resp_header(ranged, "content-range") == ["bytes 2-4/8"]
    assert get_resp_header(ranged, "content-length") == ["3"]

    suffix =
      conn
      |> init_test_session(user_token: token)
      |> put_req_header("range", "bytes=-2")
      |> get(path)

    assert response(suffix, 206) == "gh"

    open =
      conn
      |> init_test_session(user_token: token)
      |> put_req_header("range", "bytes=6-")
      |> get(path)

    assert response(open, 206) == "gh"
  end

  test "download=1 offers the original as an attachment and keeps ranges", %{
    conn: conn,
    token: token,
    movie: movie,
    media_file: file,
    physical_file: physical_file
  } do
    path = ~p"/movies/#{movie.id}/media/#{file.id}"
    session = init_test_session(conn, user_token: token)

    plain = get(session, path)
    assert get_resp_header(plain, "content-disposition") == []

    download = get(session, path <> "?download=1")
    assert response(download, 200) == "abcdefgh"

    assert get_resp_header(download, "content-disposition") == [
             ~s(attachment; filename="film.mp4"; filename*=UTF-8''film.mp4)
           ]

    ranged = session |> put_req_header("range", "bytes=2-4") |> get(path <> "?download=1")
    assert response(ranged, 206) == "cde"
    assert [_] = get_resp_header(ranged, "content-disposition")

    head = head(session, path <> "?download=1")
    assert [_] = get_resp_header(head, "content-disposition")

    renamed = Path.join(Path.dirname(physical_file), ~s(Película "uno"%.mp4))
    File.rename!(physical_file, renamed)

    Repo.update_all(
      from(m in MediaFileSchema, where: m.id == ^file.id),
      set: [relative_path: Path.basename(renamed)]
    )

    accented = get(session, path <> "?download=1")

    assert get_resp_header(accented, "content-disposition") == [
             ~s(attachment; filename="Pel_cula _uno__.mp4"; filename*=UTF-8''Pel%C3%ADcula%20%22uno%22%25.mp4)
           ]
  end

  test "HEAD returns headers without a body and invalid ranges return no bytes", %{
    conn: conn,
    token: token,
    movie: movie,
    media_file: file
  } do
    path = ~p"/movies/#{movie.id}/media/#{file.id}"
    head_conn = conn |> init_test_session(user_token: token) |> head(path)
    assert head_conn.status == 200
    assert head_conn.state == :sent
    assert response(head_conn, 200) == ""
    assert get_resp_header(head_conn, "content-length") == ["8"]

    outside =
      conn
      |> init_test_session(user_token: token)
      |> put_req_header("range", "bytes=8-")
      |> get(path)

    assert outside.status == 416
    assert get_resp_header(outside, "content-range") == ["bytes */8"]
    refute response(outside, 416) =~ "abcdefgh"

    for range <- ["bytes=0-1,4-5", "bytes=wat"] do
      invalid =
        conn
        |> init_test_session(user_token: token)
        |> put_req_header("range", range)
        |> get(path)

      assert invalid.status == 400
      refute response(invalid, 400) =~ "abcdefgh"
    end
  end

  test "denies missing or revoked sessions and another movie", %{
    conn: conn,
    token: token,
    movie: movie,
    media_file: file
  } do
    path = ~p"/movies/#{movie.id}/media/#{file.id}"
    assert conn |> get(path) |> response(401) == ""

    other =
      Repo.insert!(movie_changeset(%{provider: :tmdb, provider_id: 803, title: "Other"}))

    wrong_path = ~p"/movies/#{other.id}/media/#{file.id}"
    assert conn |> init_test_session(user_token: token) |> get(wrong_path) |> response(404) == ""

    assert :ok = Accounts.end_session(token)
    assert conn |> init_test_session(user_token: token) |> get(path) |> response(401) == ""
  end

  test "does not serve a file changed after inventory", %{
    conn: conn,
    token: token,
    movie: movie,
    media_file: file,
    physical_file: physical_file
  } do
    File.write!(physical_file, "different content")
    path = ~p"/movies/#{movie.id}/media/#{file.id}"
    result = conn |> init_test_session(user_token: token) |> get(path)
    assert result.status in [404, 409]
    refute response(result, result.status) =~ "different content"
  end

  test "serves extracted subtitles with the video's authorization, in session time", %{
    conn: conn,
    token: token,
    movie: movie,
    media_file: file
  } do
    PlaybackNegotiationFixtures.inspect!(file, "matroska", "aac", [
      %{"kind" => "subtitle", "codec" => "subrip", "index" => 2, "language" => "spa"},
      %{"kind" => "subtitle", "codec" => "hdmv_pgs_subtitle", "index" => 3},
      %{"kind" => "subtitle", "codec" => "ass", "index" => 4}
    ])

    Repo.insert!(%SubtitleTrackSchema{
      media_file_id: file.id,
      observed_revision: 1,
      stream_index: 2,
      webvtt: "WEBVTT\n\n00:01:00.000 --> 00:01:02.000\nHola\n",
      inserted_at: DateTime.utc_now()
    })

    path = ~p"/movies/#{movie.id}/media/#{file.id}/subtitles/2"
    assert conn |> get(path) |> response(401) == ""
    authenticated = init_test_session(conn, user_token: token)

    served = get(authenticated, path)
    assert response(served, 200) == "WEBVTT\n\n00:01:00.000 --> 00:01:02.000\nHola\n"
    assert get_resp_header(served, "content-type") == ["text/vtt; charset=utf-8"]
    assert get_resp_header(served, "cache-control") == ["private, no-store"]

    shifted = get(authenticated, path <> "?offset_ms=30000")
    assert response(shifted, 200) == "WEBVTT\n\n00:00:30.000 --> 00:00:32.000\nHola\n"

    other = Repo.insert!(movie_changeset(%{provider: :tmdb, provider_id: 804, title: "Other"}))

    # Image tracks, tracks not extracted yet, invalid input and another movie read as absent.
    for missing <- [
          ~p"/movies/#{movie.id}/media/#{file.id}/subtitles/3",
          ~p"/movies/#{movie.id}/media/#{file.id}/subtitles/4",
          ~p"/movies/#{movie.id}/media/#{file.id}/subtitles/x",
          path <> "?offset_ms=-1",
          ~p"/movies/#{other.id}/media/#{file.id}/subtitles/2"
        ] do
      assert authenticated |> get(missing) |> response(404) == ""
    end
  end

  test "serves an episode's subtitles only for the episode its file belongs to", %{
    conn: conn,
    token: token
  } do
    library =
      Repo.insert!(%LibrarySchema{
        name: "Series",
        path: "/series-subtitles-#{System.unique_integer([:positive])}",
        content_type: :series
      })

    [first, second] =
      for {name, number} <- [{"Show S01E01.mkv", 1}, {"Show S01E02.mkv", 2}] do
        file =
          Repo.insert!(%MediaFileSchema{
            library_id: library.id,
            relative_path: name,
            size_bytes: 8,
            modified_at: ~U[2026-10-03 00:00:00.000000Z],
            availability: :available,
            revision: 1,
            last_seen_generation: UUID.generate()
          })

        %{episode_ids: [episode_id]} = SeriesFixtures.identify(file, 1, [number])
        %{file: file, episode_id: episode_id}
      end

    PlaybackNegotiationFixtures.inspect!(first.file, "matroska", "aac", [
      %{"kind" => "subtitle", "codec" => "subrip", "index" => 2}
    ])

    Repo.insert!(%SubtitleTrackSchema{
      media_file_id: first.file.id,
      observed_revision: 1,
      stream_index: 2,
      webvtt: "WEBVTT\n",
      inserted_at: DateTime.utc_now()
    })

    authenticated = init_test_session(conn, user_token: token)
    path = ~p"/episodes/#{first.episode_id}/media/#{first.file.id}/subtitles/2"
    assert authenticated |> get(path) |> response(200) == "WEBVTT\n"
    assert conn |> get(path) |> response(401) == ""

    other = ~p"/episodes/#{second.episode_id}/media/#{first.file.id}/subtitles/2"
    assert authenticated |> get(other) |> response(404) == ""
  end

  test "serves a video's own sidecar subtitles, with and without embedded ones", %{
    conn: conn,
    token: token,
    movie: movie,
    media_file: file
  } do
    webvtt = "WEBVTT\n\n01:00.000 --> 01:02.000\nHola\n"
    sidecar = sidecar!(file.id, "film.es.srt", %{webvtt: webvtt})
    pending = sidecar!(file.id, "film.en.srt", %{})
    failed = sidecar!(file.id, "film.fr.srt", %{failure_reason: :invalid_output})

    other_file =
      Repo.insert!(%MediaFileSchema{
        library_id: file.library_id,
        relative_path: "other.mp4",
        size_bytes: 8,
        modified_at: ~U[2026-10-03 00:00:00.000000Z],
        last_seen_generation: UUID.generate()
      })

    foreign = sidecar!(other_file.id, "other.es.srt", %{webvtt: webvtt})

    url = fn id -> ~p"/movies/#{movie.id}/media/#{file.id}" <> "/subtitles/sidecar-#{id}" end
    path = url.(sidecar.id)
    authenticated = init_test_session(conn, user_token: token)

    assert conn |> get(path) |> response(401) == ""
    assert authenticated |> get(path) |> response(200) == webvtt

    assert authenticated |> get(path <> "?offset_ms=30000") |> response(200) =~
             "00:00:30.000 --> 00:00:32.000"

    # Another file's sidecar, unconverted ones and invalid input read as absent.
    for id <- [foreign.id, pending.id, failed.id, 0, "x"] do
      assert authenticated |> get(url.(id)) |> response(404) == ""
    end

    PlaybackNegotiationFixtures.inspect!(file, "matroska", "aac", [
      %{"kind" => "subtitle", "codec" => "hdmv_pgs_subtitle", "index" => 2}
    ])

    {:ok, actor} = Accounts.fetch_authenticated_user(token)
    assert {:ok, source} = Playback.start_video(actor, {:movie, movie.id}, file.id)
    assert Enum.map(source.subtitles, & &1.id) == [2, {:sidecar, sidecar.id}]
    assert authenticated |> get(path) |> response(200) == webvtt
  end

  defp sidecar!(file_id, name, attrs) do
    %SidecarSubtitleSchema{
      media_file_id: file_id,
      file_name: name,
      size_bytes: 8,
      modified_at: ~U[2026-10-03 00:00:00.000000Z]
    }
    |> struct!(attrs)
    |> Repo.insert!()
  end

  defp movie_changeset(attrs),
    do: MovieSchema.changeset(%MovieSchema{}, Map.put_new(attrs, :provider, :tmdb))
end
