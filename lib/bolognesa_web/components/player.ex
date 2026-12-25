defmodule BolognesaWeb.Player do
  @moduledoc "Shared authorized playback controls for movie and episode pages."
  use BolognesaWeb, :html
  attr :prefix, :string, required: true
  attr :kind, :atom, required: true
  attr :entry_id, :integer, required: true
  attr :viewer_id, :integer, required: true
  attr :attempt, BolognesaWeb.LiveSupport.PlaybackAttempt, required: true
  attr :class, :string, default: nil
  attr :poster, :string, default: nil
  attr :retry_file_id, :integer, default: nil
  attr :admin?, :boolean, default: false
  @spec player(map()) :: Phoenix.LiveView.Rendered.t()
  def player(assigns) do
    attempt = assigns.attempt

    assigns =
      assigns
      |> assign(
        playback_error: error_message(attempt.error, assigns.admin?),
        playback_error_reason: error_reason(attempt.error),
        video_id: video_id(assigns.prefix, attempt),
        video_src: video_src(assigns.kind, assigns.entry_id, attempt)
      )

    ~H"""
    <section
      :if={@attempt.file_id || @playback_error}
      id={"#{@prefix}-player"}
      class={@class}
      aria-label={gettext("Reproductor")}
    >
      <div
        id={"#{@prefix}-video-frame"}
        phx-hook="VideoPlayer"
        tabindex="0"
        role="group"
        aria-label={gettext("Reproductor")}
        data-captures-arrows
        data-attempt-id={@attempt.id}
        data-playback-phase={@attempt.phase}
        data-playback-probe={@attempt.probe && Jason.encode!(@attempt.probe)}
        data-transport={@attempt.plan && @attempt.plan.transport}
        data-support-evidence={
          if @attempt.plan && @attempt.plan.transport == :native_hls, do: "inferred"
        }
        data-video-id={@video_id}
        data-file-id={@attempt.file_id}
        data-start-ms={@attempt.start && @attempt.start.position_ms}
        data-recovery-scope={"#{@viewer_id}:#{@kind}:#{@entry_id}"}
        data-session-id={@attempt.session && @attempt.session.id}
        data-audio-tracks={
          !@playback_error && @attempt.session && @attempt.phase == :ready &&
            Jason.encode!(audio_tracks(@attempt))
        }
        data-subtitle-tracks={
          !@playback_error && @attempt.phase == :ready && @attempt.subtitle_tracks != [] &&
            Jason.encode!(subtitle_tracks(@kind, @entry_id, @attempt))
        }
        data-paused-server={to_string(@attempt.stream_paused?)}
        data-autoplay={
          to_string(@attempt.phase == :ready && (!@attempt.session || @attempt.stream_autoplay?))
        }
        data-offset-ms={@attempt.session && @attempt.session.offset_ms}
        data-duration-ms={@attempt.session && @attempt.session.duration_ms}
        data-src={!@playback_error && @video_src}
        data-playback-error={@playback_error}
        data-retry-file-id={@attempt.file_id || @retry_file_id}
        data-retry-label={gettext("Reintentar reproducción")}
        data-compatible-playback-available={to_string(@attempt.compatible_available?)}
        data-compatible-playback-label={gettext("Probar reproducción compatible")}
        class={["bolognesa-video-frame", @playback_error && "bolognesa-video-frame-error"]}
      >
        <div id={"#{@prefix}-video-ui"} phx-update="ignore">
          <media-i18n lang={Gettext.get_locale(BolognesaWeb.Gettext)}>
            <video
              id={@video_id}
              autoplay={@attempt.phase == :ready && !@attempt.session}
              controls
              playsinline
              preload="metadata"
              src={!@playback_error && !@attempt.session && @video_src}
              poster={@poster}
              class="aspect-video w-full bg-black"
            >
              {gettext("Tu navegador no admite la reproducción de vídeo.")}
            </video>
          </media-i18n>
        </div>
        <div
          :if={@attempt.phase in [:checking, :preparing] && !@playback_error}
          class="bolognesa-video-status"
        >
          <p
            :if={@attempt.phase == :checking}
            role="status"
            id={"#{@prefix}-playback-checking"}
            class="motion-safe:animate-pulse"
          >
            {gettext("Comprobando compatibilidad del navegador…")}
          </p>
          <p
            :if={@attempt.phase == :preparing}
            role="status"
            id={"#{@prefix}-playback-preparing"}
            class="motion-safe:animate-pulse"
          >
            {gettext("Preparando vídeo…")}
          </p>
          <p :if={@attempt.refresh == :succeeded} role="status" id={"#{@prefix}-refresh-done"}>
            {gettext("Análisis completado")}
          </p>
        </div>
        <div :if={@playback_error} class="bolognesa-video-error">
          <p id={"#{@prefix}-playback-error"} role="alert" data-reason={@playback_error_reason}>
            {@playback_error}
          </p>
          <div class="bolognesa-video-error-actions">
            <Button.button
              :if={@retry_file_id}
              id={"#{@prefix}-retry-playback"}
              type="button"
              phx-click="play"
              phx-value-file_id={@attempt.file_id || @retry_file_id}
            >{gettext("Reintentar reproducción")}</Button.button>
            <Button.button
              :if={@attempt.compatible_available?}
              id={"#{@prefix}-playback-compatible"}
              type="button"
              phx-click="playback_compatible"
              variant="outline"
            >{gettext("Probar reproducción compatible")}</Button.button>
            <Button.button
              :if={@attempt.file_id}
              type="button"
              phx-click="playback_original"
              variant="outline"
            >
              {gettext("Probar archivo original")}
            </Button.button>
            <Button.button
              :if={
                @admin? && @attempt.file_id &&
                  @attempt.refresh in [nil, {:rejected, :refresh_limited}]
              }
              type="button"
              phx-click="playback_refresh"
              variant="outline"
            >
              {gettext("Actualizar análisis")}
            </Button.button>
          </div>
          <p
            :if={@attempt.refresh == :requested}
            id={"#{@prefix}-refresh-status"}
            role="status"
            class="text-xs text-muted motion-safe:animate-pulse"
          >
            {gettext("Analizando…")}
          </p>
          <p
            :if={refresh_message(@attempt.refresh)}
            id={"#{@prefix}-refresh-status"}
            role="status"
            class="text-xs text-muted"
          >
            {refresh_message(@attempt.refresh)}
          </p>
        </div>
      </div>
    </section>
    """
  end

  attr :prefix, :string, required: true
  attr :offer, :map, default: nil, doc: "the `:resume_offer` assign: `%{file_id, position_ms}`"

  @doc "Asks whether to continue from the saved position; Continue takes focus for the TV remote."
  @spec resume_prompt(map()) :: Phoenix.LiveView.Rendered.t()
  def resume_prompt(assigns) do
    ~H"""
    <section
      :if={@offer}
      id={"#{@prefix}-resume"}
      aria-label={gettext("Reanudar reproducción")}
      class="grid aspect-video w-full place-content-center justify-items-center gap-4 rounded-lg bg-black p-6 text-center"
    >
      <div class="flex flex-wrap justify-center gap-3">
        <Button.button
          id={"#{@prefix}-resume-continue"}
          type="button"
          phx-click="resume_playback"
          phx-mounted={JS.focus()}
        >
          {gettext("Continuar desde %{time}", time: clock(@offer.position_ms))}
        </Button.button>
        <Button.button
          id={"#{@prefix}-resume-restart"}
          type="button"
          phx-click="restart_playback"
          variant="outline"
        >
          {gettext("Empezar desde el principio")}
        </Button.button>
      </div>
    </section>
    """
  end

  # 42:10, or 1:02:03 past the hour.
  defp clock(ms) do
    total = div(ms, 1000)
    minutes = "#{div(rem(total, 3600), 60)}:#{two_digits(rem(total, 60))}"

    case div(total, 3600) do
      0 -> minutes
      hours -> "#{hours}:#{String.pad_leading(minutes, 5, "0")}"
    end
  end

  defp two_digits(number), do: number |> Integer.to_string() |> String.pad_leading(2, "0")

  attr :prefix, :string, required: true
  attr :attempt, BolognesaWeb.LiveSupport.PlaybackAttempt, required: true

  @doc "Quiet control, shown beside the player actions, to retry with compatible playback."
  @spec playback_compatible(map()) :: Phoenix.LiveView.Rendered.t()
  def playback_compatible(assigns) do
    ~H"""
    <Button.button
      :if={!@attempt.error && @attempt.compatible_available? && @attempt.phase in [:ready, :error]}
      id={"#{@prefix}-playback-compatible"}
      type="button"
      phx-click="playback_compatible"
      variant="ghost"
      size="sm"
      class="playback-compatible"
    >
      <.icon name="hero-arrow-path" class="size-4" />
      {gettext("Probar reproducción compatible")}
    </Button.button>
    """
  end

  attr :attempt, BolognesaWeb.LiveSupport.PlaybackAttempt, required: true

  @spec playback_mode(map()) :: Phoenix.LiveView.Rendered.t()
  def playback_mode(assigns) do
    ~H"""
    <p
      :if={@attempt.file_id && @attempt.phase in [:ready, :preparing] && !@attempt.error}
      id="playback-mode"
      class="text-xs leading-6 text-muted"
    >
      <span class="font-medium text-ink">{gettext("Modo de reproducción:")}</span>
      <span :if={!@attempt.session}>{gettext("Reproducción directa")}</span>
      <span :if={@attempt.session && @attempt.session.plan.mode == :remux}>{gettext(
        "Remultiplexado sin conversión"
      )}</span>
      <span :if={@attempt.session && @attempt.session.plan.mode == :video_conversion}>{gettext(
        "Transcodificación de vídeo"
      )}</span>
      <span :if={@attempt.session && @attempt.session.plan.mode == :audio_conversion}>
        {gettext("Transcodificación de audio")}
      </span>
      <span :if={@attempt.session && @attempt.session.plan.mode == :full_conversion}>
        {gettext("Transcodificación de vídeo y audio")}
      </span>
    </p>
    """
  end

  @file_unavailable [:missing, :source_changed, :source_inaccessible, :unreadable, :unsafe_entry]

  # These failures are fixed by rescanning or reinspecting, which members cannot do.
  @admin_fixable [:metadata_required | @file_unavailable]

  @unreadable [
    :source_inaccessible,
    :unsafe_entry,
    :unreadable,
    :source_changed,
    :unsupported,
    :invalid_output
  ]

  defp error_message({:preparation, reason}, false) when reason in @admin_fixable,
    do: gettext("No se puede reproducir este archivo. Avisa al administrador.")

  defp error_message(error, _admin?), do: error_message(error)

  defp error_message(nil), do: nil

  defp error_message({:preparation, reason}) when reason in @file_unavailable,
    do: gettext("El archivo ya no está disponible. Revisa la biblioteca y vuelve a escanear.")

  defp error_message({:preparation, :metadata_required}),
    do: gettext("Faltan datos técnicos. Actualiza el análisis o prueba el archivo original.")

  defp error_message({:preparation, :no_video}),
    do: gettext("Este archivo no contiene una pista de vídeo reproducible.")

  defp error_message({:preparation, :detection_unknown}),
    do: gettext("No se pudo detectar la compatibilidad de este navegador.")

  defp error_message({:preparation, reason})
       when reason in [:unsupported, :unsupported_conversion],
       do: gettext("Este navegador no admite una versión segura de este vídeo.")

  defp error_message({:transcode, :interrupted}),
    do: gettext("La reproducción se ha interrumpido. Vuelve a intentarlo.")

  defp error_message(_error),
    do: gettext("No se pudo preparar esta versión. Vuelve a intentarlo.")

  defp refresh_message({:rejected, :refresh_limited}),
    do: gettext("Se analizó hace un momento. Espera unos segundos y vuelve a intentarlo.")

  defp refresh_message({:rejected, reason}) when reason in [:missing, :source_changed],
    do: error_message({:preparation, reason})

  defp refresh_message({:rejected, _reason}),
    do: gettext("No se pudo solicitar el análisis. Vuelve a intentarlo más tarde.")

  defp refresh_message({:failed, reason}) when reason in @unreadable,
    do: gettext("El análisis ha fallado: no se pudo acceder al archivo o leerlo.")

  defp refresh_message({:failed, :timeout}),
    do: gettext("El análisis ha fallado: se agotó el tiempo.")

  defp refresh_message({:failed, :tool_unavailable}),
    do: gettext("El análisis ha fallado: la herramienta de análisis no está disponible.")

  defp refresh_message({:failed, _reason}),
    do: gettext("El análisis ha fallado: error inesperado.")

  defp refresh_message(:timed_out),
    do: gettext("El análisis sigue en curso. Reintenta más tarde.")

  defp refresh_message(_refresh), do: nil

  defp error_reason(nil), do: nil

  defp error_reason({:preparation, reason}) when reason in @file_unavailable,
    do: "file_unavailable"

  defp error_reason({:preparation, _reason}), do: "preparation_failed"
  defp error_reason({:transcode, _stage}), do: "transcode_failed"

  # Video.js audio track items for the skin's Audio menu, which hides with fewer than two.
  defp audio_tracks(%{audio_tracks: tracks, plan: plan}) do
    current = plan && plan.audio_index

    tracks
    |> Enum.with_index(1)
    |> Enum.map(fn {track, number} ->
      %{
        id: to_string(track.index),
        label: audio_label(track, number),
        language: track.language,
        enabled: track.index == current
      }
    end)
  end

  # Codec and channels tell apart tracks that share a language, or have none.
  defp audio_label(track, number) do
    name = track_name(track, gettext("Pista %{number}", number: number))

    details = [track.codec && String.upcase(track.codec), channels_label(track.channels)]
    Enum.join([name | Enum.reject(details, &is_nil/1)], " · ")
  end

  defp channels_label(nil), do: nil
  defp channels_label(1), do: gettext("mono")
  defp channels_label(2), do: gettext("estéreo")
  defp channels_label(channels), do: gettext("%{count} canales", count: channels)

  # `<track>` elements for the skin's Captions menu. Unsupported tracks have no source; the
  # browser disables the items whose id ends in "-unsupported".
  defp subtitle_tracks(kind, entry, attempt) do
    attempt.subtitle_tracks
    |> Enum.with_index(1)
    |> Enum.map(fn {track, number} ->
      key = track_key(track.id)

      %{
        id: "bolognesa-subtitles-#{key}#{if !track.supported?, do: "-unsupported"}",
        label: subtitle_label(track, number),
        language: if(track.language not in [nil, "und"], do: track.language),
        src: if(track.supported?, do: subtitles_url(kind, entry, attempt.file_id, key))
      }
    end)
  end

  defp track_key({:sidecar, id}), do: "sidecar-#{id}"
  defp track_key(index), do: to_string(index)

  defp subtitle_label(track, number) do
    name = track_name(track, gettext("Subtítulos %{number}", number: number))
    forced = track.forced? && gettext("forzados")
    unsupported = !track.supported? && gettext("no compatible")
    Enum.join([name | Enum.filter([forced, unsupported], & &1)], " · ")
  end

  # The language when known, otherwise the numbered fallback.
  defp track_name(%{language: language}, fallback) when language in [nil, "und"], do: fallback
  defp track_name(%{language: language}, _fallback), do: String.upcase(language)

  defp subtitles_url(:movie, id, file, key),
    do: ~p"/movies/#{id}/media/#{file}/subtitles/#{key}"

  defp subtitles_url(:episode, id, file, key),
    do: ~p"/episodes/#{id}/media/#{file}/subtitles/#{key}"

  defp video_id(prefix, %{session: %{id: id}}), do: "#{prefix}-video-#{id}"
  defp video_id(prefix, attempt), do: "#{prefix}-video-#{attempt.file_id}"

  defp video_src(_kind, _entry, %{phase: phase}) when phase != :ready, do: nil
  defp video_src(_kind, _entry, %{file_id: nil}), do: nil

  defp video_src(kind, entry, %{session: nil} = attempt),
    do: media_url(kind, entry, attempt.file_id)

  defp video_src(kind, entry, %{stream_ready?: true} = attempt),
    do: hls_url(kind, entry, attempt.file_id, attempt.session.id)

  defp video_src(_kind, _entry, _attempt), do: nil

  defp media_url(:movie, id, file), do: ~p"/movies/#{id}/media/#{file}"
  defp media_url(:episode, id, file), do: ~p"/episodes/#{id}/media/#{file}"

  defp hls_url(:movie, id, file, session),
    do: ~p"/movies/#{id}/media/#{file}/hls/#{session}/index.m3u8"

  defp hls_url(:episode, id, file, session),
    do: ~p"/episodes/#{id}/media/#{file}/hls/#{session}/index.m3u8"
end
