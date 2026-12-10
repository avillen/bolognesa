import test from "node:test"
import assert from "node:assert/strict"
import {audioSwitch, serverAudioFeature, updateServerAudio} from "../js/video/player/audio_switch.mjs"

test("an audio switch reports the whole-file position and play state", () => {
  const video = {currentTime: 2.5049, paused: false, fileTimeline: {offset: 120}}

  assert.deepEqual(audioSwitch(video, "s1", "2"),
    {session_id: "s1", audio_index: "2", position_ms: "122504", playing: true})
  assert.equal(audioSwitch({...video, paused: true}, "s1", "2").playing, false)
})

test("the Audio menu lists the server's tracks and a choice restarts the session on it", () => {
  const nativeSelected = []
  const native = {
    name: "audioTrack",
    state: () => ({audioTrackList: [], selectAudioTrack: id => nativeSelected.push(id)}),
    attach({set}) { set({audioTrackList: []}) },
  }
  const video = Object.assign(new EventTarget(), {currentTime: 5, paused: false, fileTimeline: {offset: 0}})
  const pushed = []
  const lists = []
  const feature = serverAudioFeature(native)
  feature.attach({target: {media: video}, set: ({audioTrackList}) => lists.push(audioTrackList)})
  const state = feature.state({target: () => ({media: video})})
  assert.deepEqual(lists, [[]])

  const tracks = [
    {id: "1", label: "Pista 1 · AC3", language: null, enabled: true},
    {id: "2", label: "ENG · AAC", language: "eng", enabled: false},
  ]
  const data = {audioTracks: JSON.stringify(tracks), sessionId: "s1"}
  updateServerAudio(video, data, (...event) => pushed.push(event))
  assert.deepEqual(lists.at(-1), tracks)
  // An unrelated LiveView patch republishes nothing.
  updateServerAudio(video, {...data}, (...event) => pushed.push(event))
  assert.equal(lists.length, 2)

  state.selectAudioTrack("2")
  assert.deepEqual(pushed, [["playback_audio", {session_id: "s1", audio_index: "2", position_ms: "5000", playing: true}]])
  assert.deepEqual(nativeSelected, [])

  // Direct playback has no server tracks: the browser's own list and selection return.
  updateServerAudio(video, {sessionId: undefined}, (...event) => pushed.push(event))
  assert.deepEqual(lists.at(-1), [])
  state.selectAudioTrack("0")
  assert.deepEqual(nativeSelected, ["0"])
})
