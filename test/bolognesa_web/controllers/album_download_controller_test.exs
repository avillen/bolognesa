defmodule BolognesaWeb.AlbumDownloadControllerTest do
  use BolognesaWeb.ConnCase, async: false

  import Bolognesa.MusicFixtures

  alias Bolognesa.Accounts
  alias Bolognesa.Infrastructure.LocalSourcePath
  alias Bolognesa.Repo
  alias Ecto.Changeset

  setup %{conn: conn} do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "album-download@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} =
      Accounts.start_session("album-download@example.com", "correct horse battery staple")

    base = hd(Application.fetch_env!(:bolognesa, :library_roots))
    directory = Path.join(base, "album-download-#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(directory, "album"))
    on_exit(fn -> File.rm_rf!(directory) end)
    {:ok, physical} = LocalSourcePath.canonical_directory(directory)

    library = Repo.update!(Changeset.change(music_fixture().library, path: physical))
    first = track(library, "album/one.mp3", %{"title" => "Canción", "track" => "1"}, "uno")
    second = track(library, "album/two.mp3", %{"title" => "canción", "track" => "1"}, "segundo")
    unready = track(library, "album/three.mp3", %{"title" => "Later", "track" => "3"}, "no")
    Repo.update!(Changeset.change(unready.file, revision: 2))

    {:ok,
     session: init_test_session(conn, user_token: token),
     library: library,
     first: first,
     second: second,
     path: ~p"/music/albums/#{first.track.album_id}/download"}
  end

  test "sends the ready tracks as one ZIP with download headers", %{session: session, path: path} do
    conn = get(session, path)

    body = response(conn, 200)
    assert get_resp_header(conn, "content-type") == ["application/zip"]
    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
    assert get_resp_header(conn, "content-length") == [Integer.to_string(byte_size(body))]

    assert get_resp_header(conn, "content-disposition") == [
             ~s(attachment; filename="Banda - _lbum_uno.zip"; filename*=UTF-8''Banda%20-%20%C3%81lbum_uno.zip)
           ]

    assert {:ok, files} = :zip.unzip(body, [:memory])

    assert Enum.map(files, fn {name, bytes} -> {List.to_string(name), bytes} end) == [
             {"01 - Canción.mp3", "uno"},
             {"01 - canción (2).mp3", "segundo"}
           ]
  end

  test "HEAD returns the length without a body", %{session: session, path: path} do
    conn = head(session, path)

    assert response(conn, 200) == ""
    assert [_] = get_resp_header(conn, "content-length")
  end

  test "rejects anonymous requests", %{conn: conn, path: path} do
    assert conn |> get(path) |> response(401) == ""
  end

  test "an unknown album or another library's album is not found", %{
    session: session,
    library: library,
    path: path
  } do
    other = refresh_fixture(tags: %{"album" => "Elsewhere"})

    assert session |> get(~p"/music/albums/999999999/download") |> json_response(404)
    assert session |> get(path <> "?library_id=#{other.library.id}") |> json_response(404)
    assert session |> get(path <> "?library_id=#{library.id}") |> response(200)
    assert session |> get(path <> "?library_id=x") |> json_response(400)
  end

  test "a track that cannot be opened fails before any byte is sent", %{
    session: session,
    library: library,
    path: path
  } do
    File.rm!(Path.join(library.path, "album/two.mp3"))

    assert session |> get(path) |> response(404) == ""
  end

  defp track(library, relative_path, tags, bytes) do
    tags = Map.merge(%{"album" => "Álbum/uno", "album_artist" => "Banda"}, tags)
    fixture = refresh_fixture(library: library, relative_path: relative_path, tags: tags)
    file = Path.join(library.path, relative_path)
    File.write!(file, bytes)
    stat = File.stat!(file, time: :posix)

    %{
      fixture
      | file:
          Repo.update!(
            Changeset.change(fixture.file,
              size_bytes: byte_size(bytes),
              modified_at: DateTime.from_unix!(stat.mtime * 1_000_000, :microsecond)
            )
          )
    }
  end
end
