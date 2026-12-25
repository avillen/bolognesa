defmodule BolognesaWeb.TranscodeControllerTest do
  alias Bolognesa.MovieIdentificationFixtures
  alias Bolognesa.PlaybackNegotiationFixtures
  alias Ecto.UUID
  use BolognesaWeb.ConnCase, async: false

  alias Bolognesa.Accounts
  alias Bolognesa.Infrastructure.LocalSourcePath
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.MediaFileSchema
  alias Bolognesa.Infrastructure.Persistence.MovieSchema
  alias Bolognesa.Playback
  alias Bolognesa.Playback.Infrastructure.TranscodeManager
  alias Bolognesa.Repo

  test "a manifest requires an authenticated session", %{conn: conn} do
    conn = get(conn, "/movies/1/media/2/hls/00000000-0000-0000-0000-000000000000/index.m3u8")
    assert conn.status == 401
    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
  end

  test "an arbitrary segment name is rejected without bytes", %{conn: conn} do
    {:ok, _} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "hls@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("hls@example.com", "correct horse battery staple")

    for name <- [
          "secret.txt",
          "init.mp4.bak",
          "seg-1.m4s",
          "seg-000000.mp4",
          "Init.mp4",
          "seg-00000a.ts",
          "seg-" <> String.duplicate("9", 13) <> ".ts",
          "seg--00001.ts"
        ] do
      conn =
        get(
          init_test_session(conn, user_token: token),
          "/movies/1/media/2/hls/00000000-0000-0000-0000-000000000000/" <> name
        )

      assert conn.status == 404
      assert conn.resp_body == ""
    end
  end

  test "serves private HLS and rejects a revoked association", %{conn: conn} do
    {:ok, actor} =
      Accounts.install_admin(%{
        name: "Ada",
        email: "hls-real@example.com",
        password: "correct horse battery staple"
      })

    {:ok, token} = Accounts.start_session("hls-real@example.com", "correct horse battery staple")
    base = hd(Application.fetch_env!(:bolognesa, :library_roots))
    directory = Path.join(base, "hls-http-#{System.unique_integer([:positive])}")
    File.mkdir_p!(directory)
    {:ok, physical} = LocalSourcePath.canonical_directory(directory)
    original = Path.join(physical, "film.avi")
    File.write!(original, "abcdefgh")
    {:ok, stat} = File.stat(original, time: :posix)

    movie =
      Repo.insert!(movie_changeset(%{provider: :tmdb, provider_id: 991, title: "Fixture"}))

    library =
      Repo.insert!(
        LibrarySchema.changeset(
          %LibrarySchema{},
          %{name: "HLS", path: physical}
        )
      )

    file =
      Repo.insert!(
        MediaFileSchema.changeset(%MediaFileSchema{}, %{
          library_id: library.id,
          relative_path: "film.avi",
          size_bytes: 8,
          modified_at: DateTime.from_unix!(stat.mtime * 1_000_000, :microsecond),
          last_seen_generation: UUID.generate()
        })
      )

    identification =
      MovieIdentificationFixtures.insert_decision!(
        %{
          media_file_id: file.id,
          observed_revision: file.revision,
          token: UUID.generate(),
          state: :manual,
          origin: :manual
        },
        movie.id
      )

    executable = Path.join(physical, "fake-ffmpeg")
    File.write!(executable, "#!/bin/sh\nexec tail -f /dev/null\n")
    File.chmod!(executable, 0o700)
    old_executable = Application.get_env(:bolognesa, :ffmpeg_executable)
    Application.put_env(:bolognesa, :ffmpeg_executable, executable)

    on_exit(fn ->
      TranscodeManager.stop_all()

      if old_executable,
        do: Application.put_env(:bolognesa, :ffmpeg_executable, old_executable),
        else: Application.delete_env(:bolognesa, :ffmpeg_executable)

      File.rm_rf!(directory)
    end)

    assert {:ok, :transcode, session} =
             PlaybackNegotiationFixtures.prepare_transcode(
               actor,
               {:movie, movie.id},
               file.id,
               0
             )

    for {request_actor, entry_id, file_id} <- [
          {%{actor | id: actor.id + 1}, movie.id, file.id},
          {actor, movie.id + 1, file.id},
          {actor, movie.id, file.id + 1}
        ] do
      assert {:error, :not_found} =
               Playback.video_transcode_session(
                 request_actor,
                 {:movie, entry_id},
                 file_id,
                 session.id
               )

      assert {:ok, ^session} = TranscodeManager.lookup(session.id)
    end

    File.write!(Path.join(session.directory, "seg-000000.ts"), "synthetic segment")

    File.write!(
      Path.join(session.directory, "index.m3u8"),
      "#EXTM3U\n#EXTINF:4.0,\nseg-000000.ts\n"
    )

    handler = {__MODULE__, make_ref()}
    event = [:bolognesa, :playback, :hls, :failed]
    :ok = :telemetry.attach(handler, event, &__MODULE__.handle_telemetry/4, self())
    on_exit(fn -> :telemetry.detach(handler) end)

    path = "/movies/#{movie.id}/media/#{file.id}/hls/#{session.id}"
    missing = get(init_test_session(conn, user_token: token), path <> "/seg-000999.ts")
    assert response(missing, 404) == ""

    assert_receive {^event, %{count: 1},
                    %{
                      session_id: session_id,
                      failure_stage: :resource_read,
                      reason: :not_found,
                      resource_type: :segment,
                      status: 404
                    }}

    assert session_id == session.id
    assert {:ok, _} = TranscodeManager.lookup(session.id)

    manifest = get(init_test_session(conn, user_token: token), path <> "/index.m3u8")
    assert response(manifest, 200) =~ "seg-000000.ts"
    assert get_resp_header(manifest, "cache-control") == ["private, no-store"]
    segment = get(init_test_session(conn, user_token: token), path <> "/seg-000000.ts")
    assert response(segment, 200) == "synthetic segment"
    assert get_resp_header(segment, "content-length") == ["17"]
    assert get_resp_header(segment, "cache-control") == ["private, no-store"]
    assert [<<"video/mp2t", _::binary>>] = get_resp_header(segment, "content-type")

    probe = head(init_test_session(conn, user_token: token), path <> "/seg-000000.ts")
    assert response(probe, 200) == ""
    assert get_resp_header(probe, "content-length") == ["17"]

    # Larger than one delivery chunk.
    large = :binary.copy("0123456789", 20_000)
    File.write!(Path.join(session.directory, "seg-000002.ts"), large)
    chunked = get(init_test_session(conn, user_token: token), path <> "/seg-000002.ts")
    assert response(chunked, 200) == large
    assert get_resp_header(chunked, "content-length") == ["200000"]

    # Copied HEVC is published as fMP4: an initialization segment and .m4s fragments.
    for name <- ["init.mp4", "seg-000001.m4s"] do
      File.write!(Path.join(session.directory, name), "synthetic fragment")
      fragment = get(init_test_session(conn, user_token: token), path <> "/" <> name)
      assert response(fragment, 200) == "synthetic fragment"
      assert get_resp_header(fragment, "content-length") == ["18"]
      assert [<<"video/mp4", _::binary>>] = get_resp_header(fragment, "content-type")
    end

    Repo.update!(MediaFileSchema.changeset(file, %{revision: file.revision + 1}))

    assert {:error, :source_changed} =
             Playback.video_transcode_session(actor, {:movie, movie.id}, file.id, session.id)

    assert {:error, :not_found} = TranscodeManager.lookup(session.id)
    Repo.update!(MediaFileSchema.changeset(file, %{revision: file.revision}))

    assert {:ok, :transcode, next_session} =
             PlaybackNegotiationFixtures.prepare_transcode(
               actor,
               {:movie, movie.id},
               file.id,
               0
             )

    File.write!(Path.join(next_session.directory, "seg-000000.ts"), "synthetic segment")
    path = "/movies/#{movie.id}/media/#{file.id}/hls/#{next_session.id}"

    Repo.delete!(identification)
    denied = get(init_test_session(conn, user_token: token), path <> "/seg-000000.ts")
    assert response(denied, 404) == ""
    assert {:error, :not_found} = TranscodeManager.lookup(next_session.id)
  end

  @spec handle_telemetry([atom()], map(), map(), pid()) :: any()
  def handle_telemetry(event, measurements, metadata, caller),
    do: send(caller, {event, measurements, metadata})

  defp movie_changeset(attrs),
    do: MovieSchema.changeset(%MovieSchema{}, Map.put_new(attrs, :provider, :tmdb))
end
