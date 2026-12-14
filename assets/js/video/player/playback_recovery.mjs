import {maxMs} from "./checkpoint_storage.mjs"
import {filePosition} from "./timeline.mjs"

// Keeps the last position in memory so a same-file retry resumes there; the server validates HLS start offsets.
export function createPlaybackRecovery(hook) {
  const {video, el} = hook
  let fileId, scope, pending, last = null, active = false, complete = false
  const read = () => last && last.scope === el.dataset.recoveryScope && last.fileId === el.dataset.fileId ? last : null
  const save = () => {
    if (!active || pending || complete || !scope || video.ended || video.error) return
    const positionMs = Math.floor(filePosition(video) * 1000)
    if (!Number.isFinite(positionMs) || positionMs < 0 || positionMs > maxMs) return
    last = {scope, fileId, positionMs, paused: video.paused}
  }
  const ended = () => { complete = true; pending = null; last = null }
  const play = () => { complete = false; save() }
  const listeners = {timeupdate: save, seeked: save, pause: save, play, ended}
  for (const [name, handler] of Object.entries(listeners)) video.addEventListener(name, handler)

  return {
    /** Optional start hint sent with the capability report; the server validates it. */
    initial() {
      const point = read()
      return point && {position_ms: point.positionMs, paused: point.paused}
    },
    suspend() { active = false },
    beforeSourceChange() { save(); active = false },
    source({retry = false} = {}) {
      if (retry || fileId !== el.dataset.fileId || scope !== el.dataset.recoveryScope) {
        scope = el.dataset.recoveryScope
        fileId = el.dataset.fileId
        pending = read()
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
      if (autoplay) video.play().catch(() => hook.diagnostics?.report("autoplay_blocked"))
      else video.pause()
    },
    save,
    destroy() {
      for (const [name, handler] of Object.entries(listeners)) video.removeEventListener(name, handler)
    },
  }
}
