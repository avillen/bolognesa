import test from "node:test"
import assert from "node:assert/strict"
import {createMusicTransport} from "../js/music/player/adapters/transport.mjs"

test("transport posts authorized track selection with CSRF and same-origin credentials", async () => {
  let captured
  const transport = createMusicTransport({csrfToken: "csrf", fetch: async (...args) => {
    captured = args
    return {ok: true, redirected: false, status: 200, headers: {get: () => "application/json"}, json: async () => ({track: {id: 3, file_id: 8, title: "Track", state: "ready"}, src: "/music/tracks/3/media/8"})}
  }})
  await transport.selectTrack({trackId: 3, fileId: 8})
  assert.equal(captured[0], "/music/playback/track")
  assert.deepEqual(JSON.parse(captured[1].body), {track_id: 3, file_id: 8})
  assert.equal(captured[1].credentials, "same-origin")
  assert.equal(captured[1].headers["X-CSRF-Token"], "csrf")
})

test("album entries keep a matching route and reject a foreign one", async () => {
  const track = {id: 3, file_id: 8, title: "Track", state: "ready"}
  const respond = tracks => createMusicTransport({csrfToken: "csrf", fetch: async () =>
    ({ok: true, redirected: false, status: 200, headers: {get: () => "application/json"}, json: async () => ({tracks})})})
  const {tracks} = await respond([{...track, src: "/music/tracks/3/media/8"}, {...track, id: 4}]).loadAlbum({albumId: 1, libraryId: null})
  assert.deepEqual(tracks.map(entry => entry.src), ["/music/tracks/3/media/8", undefined])
  await assert.rejects(respond([{...track, src: "https://example.com/a.mp3"}]).loadAlbum({albumId: 1, libraryId: null}),
    error => error.code === "unavailable")
})

test("transport maps authentication failures without parsing a redirect body", async () => {
  const transport = createMusicTransport({csrfToken: "csrf", fetch: async () => ({ok: false, redirected: true, status: 200})})
  await assert.rejects(transport.selectTrack({trackId: 3, fileId: 8}), error => error.code === "unauthenticated")
})
