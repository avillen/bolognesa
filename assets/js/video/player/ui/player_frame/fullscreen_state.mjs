/** Mirrors whether the skin is fullscreen as `data-player-fullscreen`, including WebKit's prefixed API. */
export function connectFullscreenState(skin) {
  const document = skin.ownerDocument
  const onChange = () => skin.toggleAttribute("data-player-fullscreen",
    (document.fullscreenElement || document.webkitFullscreenElement) === skin)
  document.addEventListener("fullscreenchange", onChange)
  document.addEventListener("webkitfullscreenchange", onChange)
  return () => {
    document.removeEventListener("fullscreenchange", onChange)
    document.removeEventListener("webkitfullscreenchange", onChange)
  }
}

/** The play buttons add `play=1`; their click's user activation is still valid while the frame mounts. */
export function requestFullscreenForPlay(skin) {
  const {location, defaultView: {history}} = skin.ownerDocument
  const url = new URL(location.href)
  if (url.searchParams.get("play") !== "1") return
  const request = skin.requestFullscreen ?? skin.webkitRequestFullscreen
  // A denied request leaves the player in its window.
  Promise.resolve(request?.call(skin)).catch(() => {})
  url.searchParams.delete("play")
  history.replaceState(history.state, "", url)
}
