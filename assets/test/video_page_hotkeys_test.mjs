import test from "node:test"
import assert from "node:assert/strict"
import {entryLinkId, restartThreshold, spatialDirection} from "../js/video/player/ui/player_frame/page_hotkeys.mjs"

test("n always opens the next entry", () => {
  assert.equal(entryLinkId("n", 0), "episode-next")
  assert.equal(entryLinkId("n", 600), "episode-next")
})

test("p opens the previous entry only near the start; later it restarts", () => {
  assert.equal(entryLinkId("p", 0), "episode-previous")
  assert.equal(entryLinkId("p", restartThreshold - 0.1), "episode-previous")
  assert.equal(entryLinkId("p", restartThreshold), null)
})

test("other keys are left to Video.js", () => {
  assert.equal(entryLinkId("k", 0), null)
})

test("arrows seek and change volume only while the player is focused or fullscreen", () => {
  assert.equal(spatialDirection("ArrowLeft", {playerFocused: true, fullscreen: false}), null)
  assert.equal(spatialDirection("ArrowDown", {playerFocused: false, fullscreen: true}), null)
})

test("elsewhere the arrows move focus spatially", () => {
  assert.equal(spatialDirection("ArrowLeft", {playerFocused: false, fullscreen: false}), "left")
  assert.equal(spatialDirection("ArrowDown", {playerFocused: false, fullscreen: false}), "down")
  assert.equal(spatialDirection("k", {playerFocused: false, fullscreen: false}), null)
})
