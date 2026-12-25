import {maxMs} from "./checkpoint_storage.mjs"
import {filePosition} from "./timeline.mjs"

// Saves while playing are throttled; pause, seek, page hide and teardown save at once.
const saveIntervalMs = 15000
// The server does not keep positions this early, so they are not sent.
const minimumSavedMs = 30000

// Keeps the last position in memory so a same-file retry resumes there, and saves it to the
// server for other tabs and devices. The server validates start offsets and every save.
export function createPlaybackRecovery(hook) {
  const {video, el} = hook
  let fileId, scope, attemptId, pending, last = null, active = false, complete = false, lastSent = 0
  const remembered = () =>
    last && last.scope === el.dataset.recoveryScope && last.fileId === el.dataset.fileId ? last : null
  // The saved position the viewer chose to continue from, rendered by the server with the attempt.
  const chosenStart = () => {
    const startMs = Number(el.dataset.startMs)
    return el.dataset.startMs && Number.isInteger(startMs) && startMs > 0 ?
      {positionMs: startMs, paused: el.dataset.autoplay !== "true"} : null
  }
  const send = positionMs => {
    lastSent = Date.now()
    try { hook.pushEvent("save_playback_position", {attempt_id: attemptId, file_id: fileId, position_ms: positionMs}) } catch {}
  }
  const save = (immediate = true) => {
    if (!active || pending || complete || !scope || video.ended || video.error) return
    const positionMs = Math.floor(filePosition(video) * 1000)
    if (!Number.isFinite(positionMs) || positionMs < 0 || positionMs > maxMs) return
    last = {scope, fileId, positionMs, paused: video.paused}
    if (positionMs >= minimumSavedMs && (immediate || Date.now() - lastSent >= saveIntervalMs)) send(positionMs)
  }
  const ended = () => { complete = true; pending = null; last = null }
  const play = () => { complete = false; save(false) }
  const listeners = {timeupdate: () => save(false), seeked: save, pause: save, play, ended}
  for (const [name, handler] of Object.entries(listeners)) video.addEventListener(name, handler)

  return {
    /** Optional start hint sent with the capability report; the server validates it. */
    initial() {
      const point = remembered()
      return point && {position_ms: point.positionMs, paused: point.paused}
    },
    suspend() { active = false },
    beforeSourceChange() { save(); active = false },
    source({retry = false} = {}) {
      attemptId = el.dataset.attemptId
      if (retry || fileId !== el.dataset.fileId || scope !== el.dataset.recoveryScope) {
        scope = el.dataset.recoveryScope
        fileId = el.dataset.fileId
        pending = remembered() || chosenStart()
        complete = false
      }
      if (!el.dataset.src) return false
      if (pending && el.dataset.sessionId) {
        const duration = Number(el.dataset.durationMs)
        if (duration > 0 && pending.positionMs >= duration) { pending = null; last = null }
        // The server prepared HLS at the hint sent with the capability report; another offset means it refused the hint.
        else if (Math.abs(Number(el.dataset.offsetMs) - pending.positionMs) > 1000) {
          pending = null
          hook.diagnostics?.report("restore_failed")
        }
      }
      return true
    },
    /** Before reloading this source: ready() then resumes at `seconds` with the last observed play intent. */
    resumeAt(seconds) {
      const paused = remembered()?.paused ?? el.dataset.autoplay !== "true"
      pending = last = {scope, fileId, positionMs: Math.floor(seconds * 1000), paused}
      active = false
    },
    ready() {
      const point = pending
      let restored = false
      const autoplay = point ? !point.paused : el.dataset.autoplay === "true"
      if (point && !el.dataset.sessionId) {
        if (!Number.isFinite(video.duration) || point.positionMs / 1000 >= video.duration) {
          pending = null
          last = null
        } else {
          try { video.currentTime = point.positionMs / 1000; restored = true }
          catch { hook.diagnostics?.report("restore_failed") }
        }
      } else restored = !!point
      pending = null
      active = true
      if (restored) hook.diagnostics?.report("restored")
      // A reload aborts a pending play() (AbortError); only a refusal by the browser is a blocked autoplay.
      if (autoplay) video.play().catch(error => {
        if (error?.name === "NotAllowedError") hook.diagnostics?.report("autoplay_blocked")
      })
      else video.pause()
    },
    save,
    destroy() {
      save()
      for (const [name, handler] of Object.entries(listeners)) video.removeEventListener(name, handler)
    },
  }
}
