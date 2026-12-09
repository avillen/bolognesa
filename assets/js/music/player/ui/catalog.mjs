const PARAMS = {artist: track => ({view: "albums", artist_id: track.artist_id}), album: track => ({view: "album", album_id: track.album_id})}

/** The library page of a track's artist or album, or null when the server sent no id for it. */
export function catalogHref(track, kind) {
  if (!track?.library_id || !track[`${kind}_id`]) return null
  return `/music?${new URLSearchParams({library_id: track.library_id, ...PARAMS[kind](track)})}`
}

// The links live in the root layout, outside any LiveView: data-phx-link lets LiveView navigate without a reload that would stop the audio.
export function setCatalogLink(link, href) {
  for (const [name, value] of [["href", href], ["data-phx-link", "redirect"], ["data-phx-link-state", "push"]]) href ? link.setAttribute(name, value) : link.removeAttribute(name)
}

const TONES = 6 // Mirrors BolognesaWeb.Music.Index.Components.Artwork.

/** Tints generated artwork like the album sleeve in the lists; without an album it keeps the default look. */
export function setArtTone(element, track) {
  if (!element) return
  if (Number.isInteger(track?.album_id)) element.dataset.tone = String(track.album_id % TONES)
  else delete element.dataset.tone
}
