// Image subtitle tracks are listed with this id suffix and have no cues to show.
const unsupported = id => id.endsWith("-unsupported")

const usableTracks = media => [...(media?.textTracks ?? [])].filter(track =>
  (track.kind === "subtitles" || track.kind === "captions") && !unsupported(track.id))

/** Session-relative source: an HLS session plays from zero, so the server shifts the cues by its offset. */
export const subtitleSrc = (src, offsetMs) => Number(offsetMs) > 0 ? `${src}?offset_ms=${offsetMs}` : src

/**
 * Wraps Video.js's textTrack feature so the `c` hotkey, the captions button and the Captions
 * menu never show an unsupported track.
 */
export const subtitlesFeature = native => ({
  ...native,
  state(context) {
    const state = native.state(context)
    return {...state,
      toggleSubtitles(force) {
        const tracks = usableTracks(context.target().media)
        if (!tracks.length) return false
        const showing = state.toggleSubtitles(force)
        // Video.js may pick an unsupported track by language or position: show a usable one instead.
        if (showing && !tracks.some(track => track.mode === "showing")) state.selectSubtitlesTrack(tracks[0].id)
        return showing
      },
      selectSubtitlesTrack(id) {
        if (id == null || !unsupported(id)) state.selectSubtitlesTrack(id)
      },
    }
  },
})

/**
 * Disables the unsupported items of the skin's Captions menu, which Video.js renders as
 * selectable for every text track, after each of its renders.
 */
export function disableUnsupportedSubtitles(registry) {
  const Group = registry.get("media-captions-radio-group")
  const update = Group?.prototype.update
  if (!update) return
  Group.prototype.update = function (changed) {
    update.call(this, changed)
    for (const item of this.querySelectorAll('[data-track$="-unsupported"]')) item.disabled = true
  }
}

/**
 * Keeps the video's `<track>` elements in step with the frame's `data-subtitle-tracks`. A new
 * session recreates them with its offset and keeps the showing track on.
 */
export function updateSubtitles(video, {fileId, subtitleTracks, offsetMs}) {
  if (video.subtitlesFile !== fileId) {
    video.subtitlesFile = fileId
    video.subtitlesKey = null
    for (const element of video.querySelectorAll("track")) element.remove()
  }
  // The list is only rendered while ready: preparing the next session keeps the current tracks.
  const key = subtitleTracks && `${subtitleTracks}:${offsetMs}`
  if (!key || video.subtitlesKey === key) return
  video.subtitlesKey = key
  // A new session replaces the elements: reloading the cues of a track leaves its displayed cue painted.
  const showing = new Set()
  for (const element of video.querySelectorAll("track")) {
    if (element.track?.mode === "showing") showing.add(element.id)
    element.remove()
  }
  for (const {id, label, language, src} of JSON.parse(subtitleTracks)) {
    const element = Object.assign(video.ownerDocument.createElement("track"), {id, kind: "subtitles", label})
    if (language) element.srclang = language
    if (src) element.src = subtitleSrc(src, offsetMs)
    video.append(element)
    if (showing.has(id)) element.track.mode = "showing"
  }
}
