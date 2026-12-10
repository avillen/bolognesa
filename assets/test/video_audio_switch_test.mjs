import test from "node:test"
import assert from "node:assert/strict"
import {audioSwitch} from "../js/video/player/audio_switch.mjs"

test("an audio switch reports the whole-file position and play state", () => {
  const video = {currentTime: 2.5049, paused: false, fileTimeline: {offset: 120}}

  assert.deepEqual(audioSwitch(video, "s1", "2"),
    {session_id: "s1", audio_index: "2", position_ms: "122504", playing: "true"})
  assert.equal(audioSwitch({...video, paused: true}, "s1", "2").playing, "false")
})
