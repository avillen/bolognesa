import {mediaErrorKind} from "./error_kind.mjs"

// Seconds past each decode error. A seek decodes from the previous keyframe, so a short jump may fail again.
const jumps = [2, 2, 4, 4]
// Failing with less than this played since the start or a seek suggests the format cannot be decoded at all.
const healthySeconds = 5

/** Direct-file source lifecycle; emits the existing LiveView media contract. */
export function createDirectController({video, config, pushEvent, onReady, onSkip}) {
  let reported = false, jumpIndex = 0, playedFrom = 0, target = null, reloading = false, rate = 1
  // Reloads the same source past localized damage; false when the failure belongs to the server.
  const skip = seconds => {
    if (seconds - playedFrom >= healthySeconds) jumpIndex = 0
    else if (!jumpIndex) return false
    const next = seconds + jumps[jumpIndex]
    // Recovery cannot restore a position without a finite duration: it would restart at zero.
    if (!Number.isFinite(video.duration) || !(next < video.duration)) return false
    jumpIndex++
    // Also the start of the reload: it can fail before its seek.
    target = playedFrom = next
    reloading = true
    rate = video.playbackRate
    onSkip(next)
    video.load()
    return true
  }
  const onError = () => {
    if (reported) return
    // A reload resets currentTime before it seeks.
    const seconds = reloading ? target : video.currentTime
    const kind = mediaErrorKind(video.error)
    if (kind === "media" && skip(seconds)) return
    reported = true
    const position = Number.isFinite(seconds) ? Math.max(0, Math.floor(seconds * 1000)) : 0
    pushEvent("playback_error", {file_id: config.fileId, attempt_id: config.attemptId,
      error_kind: kind, position_ms: String(position)})
  }
  // `seeking`, not `seeked`: a seek straight into damage fails before it completes.
  const onSeeking = () => {
    playedFrom = video.currentTime
    // A seek other than the jump's own starts over.
    if (target === null || Math.abs(playedFrom - target) > 0.1) jumpIndex = 0
  }
  const onLoaded = () => {
    if (reloading) video.playbackRate = rate
    reloading = false
    onReady()
  }
  const onEnded = () => pushEvent("playback_ended", {file_id: config.fileId})
  video.addEventListener("ended", onEnded)
  video.addEventListener("error", onError)
  video.addEventListener("seeking", onSeeking)
  video.addEventListener("loadedmetadata", onLoaded)
  if (video.error) onError()
  video.src = config.src || ""
  return {
    update() {},
    destroy() {
      video.removeEventListener("ended", onEnded)
      video.removeEventListener("error", onError)
      video.removeEventListener("seeking", onSeeking)
      video.removeEventListener("loadedmetadata", onLoaded)
    },
  }
}
