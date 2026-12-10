import test from "node:test"
import assert from "node:assert/strict"
import {requestFullscreenForPlay} from "../js/video/player/ui/player_frame/fullscreen_state.mjs"

function frame(href, skinProps, container) {
  const history = {state: {id: 7}, calls: [], replaceState(...args) { this.calls.push(args) }}
  const shadowRoot = {querySelector: name => name === "media-container" ? container : null}
  const skin = {ownerDocument: {location: {href}, defaultView: {history}}, shadowRoot, ...skinProps}
  return {skin, history}
}

test("play=1 requests fullscreen on the media container and removes only play from the URL, keeping history state", () => {
  let requested = 0
  let skinRequested = 0
  const container = {requestFullscreen() { requested++; return Promise.resolve() }}
  const {skin, history} = frame("http://x/episodes/1?season_page=2&play=1&part=3", {
    requestFullscreen() { skinRequested++; return Promise.resolve() },
  }, container)
  requestFullscreenForPlay(skin)
  assert.equal(requested, 1)
  assert.equal(skinRequested, 0)
  assert.equal(history.calls.length, 1)
  assert.equal(history.calls[0][0], history.state)
  assert.equal(String(history.calls[0][2]), "http://x/episodes/1?season_page=2&part=3")
})

test("falls back to the WebKit prefixed API", () => {
  let requested = 0
  const {skin} = frame("http://x/movies/1?play=1", {webkitRequestFullscreen() { requested++ }})
  requestFullscreenForPlay(skin)
  assert.equal(requested, 1)
})

test("without play=1 nothing happens", () => {
  for (const href of ["http://x/movies/1", "http://x/movies/1?play=0"]) {
    let requested = 0
    const {skin, history} = frame(href, {requestFullscreen() { requested++ }})
    requestFullscreenForPlay(skin)
    assert.equal(requested, 0)
    assert.equal(history.calls.length, 0)
  }
})

test("a denied request does not throw or leave an unhandled rejection", async () => {
  const {skin} = frame("http://x/movies/1?play=1", {requestFullscreen: () => Promise.reject(new Error("denied"))})
  assert.doesNotThrow(() => requestFullscreenForPlay(skin))
  await new Promise(resolve => setTimeout(resolve))
})
