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

/** Returns the spatial navigation direction of an arrow key the player does not own, or null. */
export function spatialDirection(key, {playerFocused, fullscreen}) {
  return playerFocused || fullscreen ? null : arrowDirections[key] || null
}

/**
 * Binds player hotkeys to the whole page and "n"/"p" to the episode navigation links.
 * Arrows seek and change volume only while focus is in the frame or in fullscreen; elsewhere they move focus.
 */
export function connectPageHotkeys({frame, skin, video}) {
  const document = skin.ownerDocument
  for (const [keys, action, value] of playerHotkeys) {
    const hotkey = document.createElement("media-hotkey")
    Object.assign(hotkey, {keys, action, value, target: "document"})
    skin.append(hotkey)
  }
  // Captures before Video.js so a handled entry key never also restarts playback.
  const onKeydown = event => {
    if (event.defaultPrevented || event.ctrlKey || event.metaKey || event.altKey ||
      event.target.closest?.("input, textarea, select, [contenteditable]")) return
    const direction = spatialDirection(event.key, {
      playerFocused: frame.contains(document.activeElement), fullscreen: Boolean(document.fullscreenElement),
    })
    if (direction) {
      // Stopping here keeps the document hotkeys from seeking; the polyfill's own listener never sees it.
      event.preventDefault()
      event.stopImmediatePropagation()
      document.defaultView.navigate?.(direction)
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
