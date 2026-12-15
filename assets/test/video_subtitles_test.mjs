import test from "node:test"
import assert from "node:assert/strict"
import {disableUnsupportedSubtitles, subtitleSrc, subtitlesFeature, updateSubtitles} from "../js/video/player/subtitles.mjs"

function fakeVideo() {
  const tracks = []
  const createElement = () => {
    const element = {
      attributes: {},
      loads: 0,
      getAttribute: name => element.attributes[name] ?? null,
      track: {mode: "disabled"},
      remove: () => tracks.splice(tracks.indexOf(element), 1),
    }
    Object.defineProperty(element, "src", {
      get: () => element.attributes.src,
      set: value => { element.attributes.src = value; element.loads += 1 },
    })
    return element
  }
  return {tracks, ownerDocument: {createElement}, querySelectorAll: () => [...tracks], append: track => tracks.push(track)}
}

const subtitleTracks = JSON.stringify([
  {id: "bolognesa-subtitles-3", label: "SPA", language: "spa", src: "/movies/1/media/2/subtitles/3"},
  {id: "bolognesa-subtitles-4-unsupported", label: "ENG · no compatible", language: "eng", src: null},
])

test("subtitle sources carry the session offset only when it is not zero", () => {
  assert.equal(subtitleSrc("/s", undefined), "/s")
  assert.equal(subtitleSrc("/s", "0"), "/s")
  assert.equal(subtitleSrc("/s", "90500"), "/s?offset_ms=90500")
})

test("tracks follow the frame and a new session recreates them with the shifted sources", () => {
  const video = fakeVideo()
  updateSubtitles(video, {fileId: "2", subtitleTracks})
  assert.deepEqual(video.tracks.map(({id, kind, label, srclang}) => ({id, kind, label, srclang})), [
    {id: "bolognesa-subtitles-3", kind: "subtitles", label: "SPA", srclang: "spa"},
    {id: "bolognesa-subtitles-4-unsupported", kind: "subtitles", label: "ENG · no compatible", srclang: "eng"},
  ])
  const [text, image] = video.tracks
  assert.equal(text.src, "/movies/1/media/2/subtitles/3")
  assert.equal(image.getAttribute("src"), null)

  // Unrelated patches and the preparation of the next session keep the same tracks.
  updateSubtitles(video, {fileId: "2", subtitleTracks})
  updateSubtitles(video, {fileId: "2", subtitleTracks: undefined, offsetMs: "60000"})
  assert.equal(text.loads, 1)

  text.track.mode = "showing"
  updateSubtitles(video, {fileId: "2", subtitleTracks, offsetMs: "60000"})
  assert.equal(video.tracks.length, 2)
  const [moved, movedImage] = video.tracks
  assert.notEqual(moved, text)
  assert.notEqual(movedImage, image)
  assert.deepEqual([moved.id, moved.label, moved.srclang], [text.id, "SPA", "spa"])
  assert.equal(moved.src, "/movies/1/media/2/subtitles/3?offset_ms=60000")
  assert.equal(movedImage.getAttribute("src"), null)
  assert.deepEqual([moved.track.mode, movedImage.track.mode], ["showing", "disabled"])

  // Another file starts without the previous file's tracks.
  updateSubtitles(video, {fileId: "5", subtitleTracks: undefined})
  assert.deepEqual(video.tracks, [])
})

test("toggling and choosing never show an unsupported track", () => {
  const image = {id: "bolognesa-subtitles-2-unsupported", kind: "subtitles", mode: "disabled"}
  const text = {id: "bolognesa-subtitles-3", kind: "subtitles", mode: "disabled"}
  const media = {textTracks: [image, text]}
  const show = id => { for (const track of media.textTracks) track.mode = track.id === id ? "showing" : "disabled" }
  const selected = []
  const native = {
    name: "textTrack",
    // Like Video.js without a language match, the first track is chosen.
    state: () => ({
      toggleSubtitles(force) {
        const on = force ?? !media.textTracks.some(track => track.mode === "showing")
        show(on ? media.textTracks[0].id : null)
        return on
      },
      selectSubtitlesTrack(id) { selected.push(id); show(id) },
    }),
  }
  const state = subtitlesFeature(native).state({target: () => ({media})})

  assert.equal(state.toggleSubtitles(), true)
  assert.deepEqual([image.mode, text.mode], ["disabled", "showing"])
  assert.equal(state.toggleSubtitles(), false)
  assert.equal(text.mode, "disabled")

  state.selectSubtitlesTrack(image.id)
  assert.deepEqual(selected, [text.id])
  state.selectSubtitlesTrack(null)
  assert.deepEqual(selected, [text.id, null])

  // With only image tracks there is nothing to turn on.
  media.textTracks = [image]
  assert.equal(state.toggleSubtitles(), false)
  assert.equal(image.mode, "disabled")
})

test("the Captions menu disables unsupported items after each render", () => {
  const items = [{disabled: false}]
  const rendered = []
  class Group {
    update(changed) { rendered.push(changed); for (const item of items) item.disabled = false }
    querySelectorAll(selector) { return selector === '[data-track$="-unsupported"]' ? items : [] }
  }
  disableUnsupportedSubtitles(new Map([["media-captions-radio-group", Group]]))
  new Group().update("changed")
  assert.deepEqual(rendered, ["changed"])
  assert.equal(items[0].disabled, true)
  // A skin without the menu is left alone.
  disableUnsupportedSubtitles(new Map())
})
