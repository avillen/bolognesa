defmodule BolognesaWeb.PlayerTest do
  alias Bolognesa.Playback.Domain.ReadModels.SubtitleTrack
  alias BolognesaWeb.LiveSupport.PlaybackAttempt
  alias BolognesaWeb.Player, as: BolognesaWebPlayer
  alias Phoenix.LiveViewTest
  use BolognesaWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "checking mounts the stable frame without any delivery URL or autoplay" do
    html =
      render_component(&BolognesaWebPlayer.player/1,
        prefix: "movie",
        kind: :movie,
        entry_id: 1,
        viewer_id: 1,
        attempt: %PlaybackAttempt{
          file_id: 2,
          phase: :checking,
          probe: %{generation: "g1", candidates: []}
        }
      )

    assert html =~ ~s(phx-hook="VideoPlayer")
    assert html =~ ~s(id="movie-video-ui" phx-update="ignore")
    refute html =~ "data-src="
    refute html =~ " src="
    refute html =~ " autoplay"
    assert html =~ ~s(data-playback-phase="checking")
  end

  test "only the administrator is offered an inspection refresh after a failure" do
    render = fn admin? ->
      render_component(&BolognesaWebPlayer.player/1,
        prefix: "movie",
        kind: :movie,
        entry_id: 1,
        viewer_id: 1,
        admin?: admin?,
        attempt: %PlaybackAttempt{
          file_id: 2,
          phase: :error,
          error: {:preparation, :metadata_required}
        }
      )
    end

    assert render.(true) =~ ~s(phx-click="playback_refresh")
    refute render.(false) =~ ~s(phx-click="playback_refresh")
    assert render.(false) =~ ~s(phx-click="playback_original")
  end

  test "the refresh feedback follows its state and the button returns only when it can" do
    Gettext.put_locale(BolognesaWeb.Gettext, "es")

    render = fn refresh ->
      render_component(&BolognesaWebPlayer.player/1,
        prefix: "movie",
        kind: :movie,
        entry_id: 1,
        viewer_id: 1,
        admin?: true,
        attempt: %PlaybackAttempt{
          file_id: 2,
          phase: :error,
          error: {:preparation, :metadata_required},
          refresh: refresh
        }
      )
    end

    assert render.(:requested) =~ "Analizando…"
    refute render.(:requested) =~ ~s(phx-click="playback_refresh")
    assert render.({:rejected, :refresh_limited}) =~ "Se analizó hace un momento"
    assert render.({:rejected, :refresh_limited}) =~ ~s(phx-click="playback_refresh")
    assert render.({:rejected, :missing}) =~ "ya no está disponible"
    assert render.({:rejected, :forbidden}) =~ "No se pudo solicitar el análisis"
    assert render.({:failed, :unreadable}) =~ "no se pudo acceder al archivo o leerlo"
    assert render.({:failed, :timeout}) =~ "se agotó el tiempo"
    assert render.({:failed, :tool_unavailable}) =~ "herramienta de análisis"
    assert render.({:failed, :attempts_exhausted}) =~ "error inesperado"
    assert render.(:timed_out) =~ "sigue en curso"
  end

  test "only the administrator is asked to rescan or reinspect after a failure" do
    Gettext.put_locale(BolognesaWeb.Gettext, "es")

    render = fn reason, admin? ->
      render_component(&BolognesaWebPlayer.player/1,
        prefix: "movie",
        kind: :movie,
        entry_id: 1,
        viewer_id: 1,
        admin?: admin?,
        attempt: %PlaybackAttempt{file_id: 2, phase: :error, error: {:preparation, reason}}
      )
    end

    member_message = "No se puede reproducir este archivo. Avisa al administrador."

    for {reason, admin_message} <- [
          metadata_required: "Actualiza el análisis",
          missing: "vuelve a escanear"
        ] do
      admin = render.(reason, true)
      assert admin =~ admin_message
      refute admin =~ member_message

      member = render.(reason, false)
      assert member =~ member_message
      refute member =~ admin_message
    end

    assert render.(:no_video, false) =~ "no contiene una pista de vídeo"
  end

  test "a ready video lists its subtitle tracks with sources only for supported ones" do
    Gettext.put_locale(BolognesaWeb.Gettext, "en")

    render = fn tracks ->
      render_component(&BolognesaWebPlayer.player/1,
        prefix: "episode",
        kind: :episode,
        entry_id: 1,
        viewer_id: 1,
        attempt: %PlaybackAttempt{file_id: 2, phase: :ready, subtitle_tracks: tracks}
      )
    end

    html =
      render.([
        %SubtitleTrack{id: 3, language: "spa", supported?: true},
        %SubtitleTrack{id: 4, language: "und", forced?: true, supported?: true},
        %SubtitleTrack{id: 5, language: "eng", supported?: false},
        %SubtitleTrack{id: {:sidecar, 7}, language: "es", forced?: true, supported?: true}
      ])

    [encoded] =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("[data-subtitle-tracks]")
      |> LazyHTML.attribute("data-subtitle-tracks")

    assert Jason.decode!(encoded) == [
             %{
               "id" => "bolognesa-subtitles-3",
               "label" => "SPA",
               "language" => "spa",
               "src" => "/episodes/1/media/2/subtitles/3"
             },
             %{
               "id" => "bolognesa-subtitles-4",
               "label" => "Subtitles 2 · forced",
               "language" => nil,
               "src" => "/episodes/1/media/2/subtitles/4"
             },
             %{
               "id" => "bolognesa-subtitles-5-unsupported",
               "label" => "ENG · unsupported",
               "language" => "eng",
               "src" => nil
             },
             %{
               "id" => "bolognesa-subtitles-sidecar-7",
               "label" => "ES · forced",
               "language" => "es",
               "src" => "/episodes/1/media/2/subtitles/sidecar-7"
             }
           ]

    refute render.([]) =~ "data-subtitle-tracks"
  end
end
