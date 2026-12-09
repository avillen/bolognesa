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

test("the focused frame seeks with Left/Right and lets Up/Down move focus out", () => {
  assert.equal(remoteKey("ArrowLeft", {focus: "frame", fullscreen: false}), null)
  assert.equal(remoteKey("ArrowRight", {focus: "frame", fullscreen: false}), null)
  assert.equal(remoteKey("ArrowDown", {focus: "frame", fullscreen: false}), "down")
  assert.equal(remoteKey("ArrowUp", {focus: "frame", fullscreen: false}), "up")
})

test("controls inside the player and fullscreen keep every arrow", () => {
  assert.equal(remoteKey("ArrowDown", {focus: "player", fullscreen: false}), null)
  assert.equal(remoteKey("ArrowDown", {focus: "frame", fullscreen: true}), null)
})

test("elsewhere the arrows move focus spatially", () => {
  assert.equal(remoteKey("ArrowLeft", {focus: "page", fullscreen: false}), "left")
  assert.equal(remoteKey("ArrowDown", {focus: "page", fullscreen: false}), "down")
  assert.equal(remoteKey("k", {focus: "page", fullscreen: false}), null)
})
