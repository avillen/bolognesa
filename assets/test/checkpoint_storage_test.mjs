import test from "node:test"
import assert from "node:assert/strict"
import {browserStorage, clampMs, maxMs} from "../js/video/player/checkpoint_storage.mjs"

test("clamps a millisecond value to the range the server accepts", () => {
  assert.equal(clampMs(-5), 0)
  assert.equal(clampMs(12.9), 12)
  assert.equal(clampMs(maxMs + 1000), maxMs)
})

test("storage is unavailable rather than throwing when the browser denies it", () => {
  assert.equal(browserStorage(), null)
  Object.defineProperty(globalThis, "sessionStorage", {configurable: true, get() { throw new Error("denied") }})
  try {
    assert.equal(browserStorage(), null)
  } finally {
    delete globalThis.sessionStorage
  }
})
