import {isEditable} from "../../../../shared/dom.mjs"
import {moveFocus} from "../../../../shared/spatial_navigation.mjs"
import {isBackKey} from "../../../../shared/remote_navigation.mjs"
import {filePosition} from "../../timeline.mjs"
import {barControls, focusedBarControl} from "./control_bar.mjs"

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
 * "control" (a button of the skin's control bar), "player" (anything else inside the skin, such
 * as an open menu or a slider) or "page". Returns "toggle" to play or pause, "controls" to enter
 * the control bar, "frame" to return to the frame, "previous" or "next" to step along the bar,
 * a spatial navigation direction, or null to leave the key to Video.js or the browser. `key` is
 * "Back" for any remote Back key.
 */
export function remoteKey(key, {focus, fullscreen}) {
  // OK on a remote is Enter: on the frame it plays or pauses, on a button it clicks natively.
  if (key === "Enter") return focus === "frame" ? "toggle" : null
  // Back on a bar button returns to the frame; elsewhere remote_navigation.mjs handles it.
  if (key === "Back") return focus === "control" && !fullscreen ? "frame" : null
  const direction = arrowDirections[key]
  if (!direction || fullscreen || focus === "player") return null
  // The focused frame keeps Left/Right for seeking; Up leaves it, since remotes have volume keys.
  if (focus === "frame") return {up: "up", down: "controls"}[direction] ?? null
  if (focus === "control") return {up: "frame", down: "down", left: "previous", right: "next"}[direction]
  return direction
}

// The server's and the skin's error actions, which sit inside the frame.
const errorActions = ".bolognesa-video-error button, .bolognesa-playback-feedback:not([hidden]) button:not([hidden])"

/**
 * Binds player hotkeys to the whole page and "n"/"p" to the episode navigation links.
 * Arrows move focus outside the player and along its control bar; the focused frame seeks with
 * Left/Right and plays with Enter.
 */
export function connectPageHotkeys({frame, skin, video}) {
  const document = skin.ownerDocument
  for (const [keys, action, value] of playerHotkeys) {
    const hotkey = document.createElement("media-hotkey")
    Object.assign(hotkey, {keys, action, value, target: "document"})
    skin.append(hotkey)
  }
  let clicked = null
  const onPointerdown = event => { clicked = event.target.closest?.("button, [tabindex]") ?? null }
  skin.shadowRoot.addEventListener("pointerdown", onPointerdown, {capture: true})
  // Captures before Video.js so a handled entry key never also restarts playback.
  const onKeydown = event => {
    if (event.defaultPrevented || event.ctrlKey || event.metaKey || event.altKey ||
      isEditable(event.target)) return
    const active = document.activeElement
    // A clicked button keeps the skin's seek and volume arrows; the remote steps from buttons it reached.
    const control = active === skin && skin.shadowRoot.activeElement !== clicked ? focusedBarControl(skin) : null
    // Error actions navigate like the rest of the page, so the arrows can leave them.
    const focus = active === frame ? "frame" : control ? "control"
      : frame.contains(active) && !active.matches(errorActions) ? "player" : "page"
    const action = remoteKey(isBackKey(event) ? "Back" : event.key, {focus, fullscreen: Boolean(document.fullscreenElement)})
    if (action) {
      // Stopping here keeps the document hotkeys from also seeking or changing the volume.
      event.preventDefault()
      event.stopImmediatePropagation()
      if (action === "toggle") {
        // With playback failed there is nothing to play: OK moves to the first error action instead.
        const errorAction = frame.querySelector(errorActions)
        if (errorAction) errorAction.focus()
        else video.paused ? video.play().catch(() => {}) : video.pause()
      } else if (action === "controls") barControls(skin)[0]?.focus({preventScroll: true})
      else if (action === "frame") frame.focus({preventScroll: true})
      else if (action === "previous" || action === "next") {
        const controls = barControls(skin)
        controls[controls.indexOf(control) + (action === "next" ? 1 : -1)]?.focus({preventScroll: true})
      // Leaving the player never lands on the video or a control inside it.
      } else moveFocus(document.defaultView, action, {exclude: focus === "page" ? undefined : frame})
      return
    }
    if (event.repeat) return
    const id = entryLinkId(event.key, filePosition(video))
    const link = id && document.getElementById(id)
    if (!link) return
    event.preventDefault()
    link.click()
  }
  document.addEventListener("keydown", onKeydown, {capture: true})
  return () => {
    document.removeEventListener("keydown", onKeydown, {capture: true})
    skin.shadowRoot.removeEventListener("pointerdown", onPointerdown, {capture: true})
  }
}
