import {isEditable, scrollPage} from "../../../../shared/remote_navigation.mjs"

// The skin's own hotkeys only listen while the player has focus; these also work from the rest of the page.
const playerHotkeys = [
  ["Space", "togglePaused"], ["k", "togglePaused"], ["m", "toggleMuted"], ["f", "toggleFullscreen"],
  ["c", "toggleSubtitles"], ["i", "togglePictureInPicture"],
  ["ArrowLeft", "seekStep"], ["ArrowRight", "seekStep"], ["j", "seekStep"], ["l", "seekStep"],
  ["ArrowUp", "volumeStep"], ["ArrowDown", "volumeStep"], [">", "speedUp"], ["<", "speedDown"],
  ["0-9", "seekToPercent"], ["Home", "seekToPercent", 0], ["End", "seekToPercent", 100], ["p", "seekToPercent", 0],
]

// Within this many seconds, "p" goes to the previous entry instead of restarting the current one.
export const restartThreshold = 3

/** Returns the id of the entry link a key opens, or null when Video.js should handle the key. */
export function entryLinkId(key, position) {
  if (key === "n") return "episode-next"
  if (key === "p" && position < restartThreshold) return "episode-previous"
  return null
}

const arrowDirections = {ArrowLeft: "left", ArrowRight: "right", ArrowUp: "up", ArrowDown: "down"}

/**
 * What a key does on the watch page, by where focus is: "frame" (the focused frame itself),
 * "player" (a control inside the skin) or "page". Returns "toggle" to play or pause, a spatial
 * navigation direction, or null to leave the key to Video.js or the browser.
 */
export function remoteKey(key, {focus, fullscreen}) {
  // OK on a remote is Enter: on the frame it plays or pauses, on a button it clicks natively.
  if (key === "Enter") return focus === "frame" ? "toggle" : null
  const direction = arrowDirections[key]
  if (!direction || fullscreen || focus === "player") return null
  // The focused frame keeps Left/Right for seeking; Up/Down leave it, since remotes have volume keys.
  if (focus === "frame" && (direction === "left" || direction === "right")) return null
  return direction
}

// The server's and the skin's error actions, which sit inside the frame.
const errorActions = ".bolognesa-video-error button, .bolognesa-playback-feedback:not([hidden]) button:not([hidden])"

/**
 * The nearest candidate above or below the frame. The polyfill's search cannot be used here:
 * it always prefers what is inside its origin, such as the video, which would trap the arrows.
 */
export function frameExit(frame, candidates, direction) {
  const origin = frame.getBoundingClientRect()
  const center = rect => rect.left + rect.width / 2
  return candidates.filter(element => !frame.contains(element)).map(element => {
    const rect = element.getBoundingClientRect()
    const gap = direction === "up" ? origin.top - rect.bottom : rect.top - origin.bottom
    return {element, gap, offset: Math.abs(center(rect) - center(origin)), shown: rect.width > 0 && rect.height > 0}
  }).filter(({gap, shown}) => shown && gap >= 0)
    .sort((a, b) => a.gap - b.gap || a.offset - b.offset)[0]?.element
}

/**
 * Binds player hotkeys to the whole page and "n"/"p" to the episode navigation links.
 * Arrows move focus outside the player; the focused frame seeks with Left/Right and plays with Enter.
 */
export function connectPageHotkeys({frame, skin, video}) {
  const document = skin.ownerDocument
  for (const [keys, action, value] of playerHotkeys) {
    const hotkey = document.createElement("media-hotkey")
    Object.assign(hotkey, {keys, action, value, target: "document"})
    skin.append(hotkey)
  }
  // Page content first, then the sidebar and the music player, like spatial navigation elsewhere.
  const leaveFrame = direction => {
    const target = [frame.closest("main"), document.documentElement].reduce((found, area) =>
      found || (area && frameExit(frame, area.focusableAreas?.({mode: "all"}) || [], direction)), null)
    if (target) target.focus()
    else scrollPage(document.defaultView, direction)
  }
  // Captures before Video.js so a handled entry key never also restarts playback.
  const onKeydown = event => {
    if (event.defaultPrevented || event.ctrlKey || event.metaKey || event.altKey ||
      isEditable(event.target)) return
    const active = document.activeElement
    // Error actions navigate like the rest of the page, so the arrows can leave them.
    const focus = active === frame ? "frame" : frame.contains(active) && !active.matches(errorActions) ? "player" : "page"
    const action = remoteKey(event.key, {focus, fullscreen: Boolean(document.fullscreenElement)})
    if (action) {
      // Stopping here keeps the document hotkeys from also seeking or changing the volume.
      event.preventDefault()
      event.stopImmediatePropagation()
      if (action === "toggle") {
        // With playback failed there is nothing to play: OK moves to the first error action instead.
        const errorAction = frame.querySelector(errorActions)
        if (errorAction) errorAction.focus()
        else video.paused ? video.play().catch(() => {}) : video.pause()
      } else if (focus === "frame") leaveFrame(action)
      else document.defaultView.navigate?.(action)
      return
    }
    if (event.repeat) return
    const id = entryLinkId(event.key, (video.fileTimeline?.offset || 0) + video.currentTime)
    const link = id && document.getElementById(id)
    if (!link) return
    event.preventDefault()
    link.click()
  }
  document.addEventListener("keydown", onKeydown, {capture: true})
  return () => document.removeEventListener("keydown", onKeydown, {capture: true})
}
