import {mediaErrorKind} from "./error_kind.mjs"

/** Direct-file source lifecycle; emits the existing LiveView media contract. */
export function createDirectController({video, config, pushEvent, onReady}) {
  let reported = false
  const onError = () => {
    if (reported) return
    reported = true
    const seconds = video.currentTime
    const position = Number.isFinite(seconds) ? Math.max(0, Math.floor(seconds * 1000)) : 0
    pushEvent("playback_error", {file_id: config.fileId, attempt_id: config.attemptId,
      error_kind: mediaErrorKind(video.error), position_ms: String(position)})
  }
  const onEnded = () => pushEvent("playback_ended", {file_id: config.fileId})
  video.addEventListener("ended", onEnded)
  video.addEventListener("error", onError)
  video.addEventListener("loadedmetadata", onReady, {once: true})
  if (video.error) onError()
  video.src = config.src || ""
  return {
    update() {},
    destroy() {
      video.removeEventListener("ended", onEnded)
      video.removeEventListener("error", onError)
      video.removeEventListener("loadedmetadata", onReady)
    },
  }
}
