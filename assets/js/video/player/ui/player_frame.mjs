import {createPlaybackFeedback} from "./player_frame/playback_feedback.mjs"
import {connectFullscreenState} from "./player_frame/fullscreen_state.mjs"
import {connectPageHotkeys} from "./player_frame/page_hotkeys.mjs"
import {updateServerAudio} from "../audio_switch.mjs"

export function createPlayerFrame({el, video, pushEvent}) {
  const document = el.ownerDocument
  // Connect the player before its skin so all controls find the player's context.
  const player = document.createElement("bolognesa-video-player")
  const skin = document.createElement("video-skin")
  video.replaceWith(player)
  skin.append(video)
  player.append(skin)
  // Slotted feedback remains visible inside the skin's fullscreen container.
  const feedback = createPlaybackFeedback({el, pushEvent})
  skin.append(feedback.element)
  const disconnectFullscreen = connectFullscreenState(skin)
  requestFullscreenForPlay(skin)
  const disconnectHotkeys = connectPageHotkeys({frame: el, skin, video})
  // The frame owns the arrows while focused, so a fresh page keeps seeking with them as before.
  if (document.activeElement === document.body) el.focus({preventScroll: true})
  video.controls = false
  video.autoplay = false
  // Dragging is a preview. Only committing the seek should restart FFmpeg.
  for (const slider of skin.shadowRoot.querySelectorAll("media-time-slider")) {
    slider.pauseOnDrag = false
    slider.addEventListener("drag-start", () => { video.scrub = {} })
    slider.addEventListener("drag-end", () => {
      const position = video.scrub?.position
      delete video.scrub
      if (position !== undefined) video.fileTimeline?.seek(position)
    })
  }
  const clearInitialLoading = () => skin.removeAttribute("data-initial-loading")
  video.addEventListener("loadeddata", clearInitialLoading)
  let fileId
  return {
    update(data) {
      feedback.update(data)
      updateServerAudio(video, data, pushEvent)
      // Session changes retain the frame; a different file starts a new opening.
      if (fileId === data.fileId) return
      fileId = data.fileId
      skin.setAttribute("data-initial-loading", "")
    },
    destroy() {
      disconnectFullscreen()
      disconnectHotkeys()
      video.removeEventListener("loadeddata", clearInitialLoading)
      feedback.destroy()
    },
  }
}

// The play buttons add `play=1`; the click's user activation is still valid while the frame mounts.
function requestFullscreenForPlay(skin) {
  const url = new URL(skin.ownerDocument.location)
  if (url.searchParams.get("play") !== "1") return
  const request = skin.requestFullscreen ?? skin.webkitRequestFullscreen
  // A denied request leaves the player in its window.
  Promise.resolve(request?.call(skin)).catch(() => {})
  url.searchParams.delete("play")
  history.replaceState(history.state, "", url)
}
