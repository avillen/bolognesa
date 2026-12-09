defmodule BolognesaWeb.PlayerTest do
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
end
