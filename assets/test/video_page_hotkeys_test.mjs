import test from "node:test"
import assert from "node:assert/strict"
import {entryLinkId, restartThreshold, remoteKey} from "../js/video/player/ui/player_frame/page_hotkeys.mjs"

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

test("OK plays or pauses on the focused frame and clicks natively elsewhere", () => {
  assert.equal(remoteKey("Enter", {focus: "frame", fullscreen: false}), "toggle")
  assert.equal(remoteKey("Enter", {focus: "frame", fullscreen: true}), "toggle")
  assert.equal(remoteKey("Enter", {focus: "player", fullscreen: false}), null)
  assert.equal(remoteKey("Enter", {focus: "page", fullscreen: false}), null)
})

test("the focused frame seeks with Left/Right, leaves upward and enters the control bar downward", () => {
  assert.equal(remoteKey("ArrowLeft", {focus: "frame", fullscreen: false}), null)
  assert.equal(remoteKey("ArrowRight", {focus: "frame", fullscreen: false}), null)
  assert.equal(remoteKey("ArrowDown", {focus: "frame", fullscreen: false}), "controls")
  assert.equal(remoteKey("ArrowUp", {focus: "frame", fullscreen: false}), "up")
})

test("a control bar button steps along the bar, returns to the frame or leaves downward", () => {
  assert.equal(remoteKey("ArrowLeft", {focus: "control", fullscreen: false}), "previous")
  assert.equal(remoteKey("ArrowRight", {focus: "control", fullscreen: false}), "next")
  assert.equal(remoteKey("ArrowUp", {focus: "control", fullscreen: false}), "frame")
  assert.equal(remoteKey("ArrowDown", {focus: "control", fullscreen: false}), "down")
  assert.equal(remoteKey("Enter", {focus: "control", fullscreen: false}), null)
})

test("Back on a control bar button returns to the frame; elsewhere the shared Back handler takes it", () => {
  assert.equal(remoteKey("Back", {focus: "control", fullscreen: false}), "frame")
  assert.equal(remoteKey("Back", {focus: "control", fullscreen: true}), null)
  assert.equal(remoteKey("Back", {focus: "player", fullscreen: false}), null)
  assert.equal(remoteKey("Back", {focus: "frame", fullscreen: false}), null)
  assert.equal(remoteKey("Back", {focus: "page", fullscreen: false}), null)
})

test("menus, sliders and fullscreen keep every arrow for Video.js", () => {
  assert.equal(remoteKey("ArrowDown", {focus: "player", fullscreen: false}), null)
  assert.equal(remoteKey("ArrowLeft", {focus: "player", fullscreen: false}), null)
  assert.equal(remoteKey("ArrowDown", {focus: "frame", fullscreen: true}), null)
  assert.equal(remoteKey("ArrowRight", {focus: "control", fullscreen: true}), null)
})

test("elsewhere the arrows move focus spatially", () => {
  assert.equal(remoteKey("ArrowLeft", {focus: "page", fullscreen: false}), "left")
  assert.equal(remoteKey("ArrowDown", {focus: "page", fullscreen: false}), "down")
  assert.equal(remoteKey("k", {focus: "page", fullscreen: false}), null)
})
