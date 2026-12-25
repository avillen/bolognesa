import test from "node:test"
import assert from "node:assert/strict"
import {createDirectController} from "../js/video/player/controllers/direct.mjs"
const mount = context => {
  context.controller = createDirectController({video: context.el, config: context.el.dataset, pushEvent: context.pushEvent, onReady() {}})
}

test("reports the failed position once and removes its listener", () => {
  const events = []
  const listeners = new Map()
  const context = {
    el: {dataset: {fileId: "7", attemptId: "attempt"}, currentTime: 12.345, error: {code: 3},
      addEventListener: (name, fn) => listeners.set(name, fn),
      removeEventListener: name => listeners.delete(name)},
    pushEvent: (...args) => events.push(args),
  }
  mount(context)
  listeners.get("error")()
  listeners.get("error")()
  assert.deepEqual(events, [["playback_error", {file_id: "7", attempt_id: "attempt", error_kind: "media", position_ms: "12345"}]])
  context.controller.destroy()
  assert.equal(listeners.size, 0)
})

test("handles an error already present when mounted and an unknown position", () => {
  const events = []
  const context = {
    el: {dataset: {fileId: "8", attemptId: "second"}, currentTime: NaN, error: {code: 4},
      addEventListener() {}, removeEventListener() {}},
    pushEvent: (...args) => events.push(args),
  }
  mount(context)
  assert.deepEqual(events, [["playback_error", {file_id: "8", attempt_id: "second", error_kind: "unknown", position_ms: "0"}]])
})

test("reports completion with the current file and cleans up", () => {
  const events = []
  const listeners = new Map()
  const context = {
    el: {dataset: {fileId: "9"}, error: null,
      addEventListener: (name, fn) => listeners.set(name, fn),
      removeEventListener: name => listeners.delete(name)},
    pushEvent: (...args) => events.push(args),
  }
  mount(context)
  listeners.get("ended")()
  assert.deepEqual(events, [["playback_ended", {file_id: "9"}]])
  context.controller.destroy()
  assert.equal(listeners.size, 0)
})

for (const [code, kind] of [[1, "aborted"], [2, "network"], [3, "media"], [4, "unknown"], [0, "unknown"]]) {
  test(`classifies media element error ${code} without promoting it to decode failure`, () => {
    const events = []
    createDirectController({video: {error: {code}, currentTime: 0,
      addEventListener() {}, removeEventListener() {}},
      config: {fileId: "9", attemptId: "current"}, pushEvent: (...event) => events.push(event), onReady() {}})
    assert.equal(events[0][1].error_kind, kind)
  })
}

// A direct source whose reload and seeks behave as the media element's do, driven by hand.
function playing(duration = 100) {
  const video = new EventTarget()
  Object.assign(video, {currentTime: 0, duration, playbackRate: 1, error: null, loads: 0,
    load() { this.loads++; this.error = null; this.currentTime = 0; this.playbackRate = 1 }})
  const events = [], skips = []
  let readies = 0
  const emit = name => video.dispatchEvent(new Event(name))
  const controller = createDirectController({video, config: {fileId: "1", attemptId: "a"},
    pushEvent: (...event) => events.push(event), onSkip: seconds => skips.push(seconds),
    onReady: () => {
      readies++
      if (skips.length) f.seek(skips.at(-1))
    }})
  const f = {video, events, skips, controller, emit, readies: () => readies,
    seek(seconds) { video.currentTime = seconds; emit("seeking") },
    fail(seconds = video.currentTime, code = 3) {
      video.currentTime = seconds; video.error = {code}; emit("error")
    },
  }
  emit("loadedmetadata")
  return f
}
const reportedAt = f => f.events.map(([name, data]) => [name, data.error_kind, data.position_ms])

test("jumps 2, 2, 4 and 4 seconds past a damaged spot, then reports the failure", () => {
  const f = playing()
  f.video.playbackRate = 1.5
  f.fail(10)
  for (let i = 0; i < 3; i++) { f.emit("loadedmetadata"); f.fail() }
  assert.deepEqual(f.skips, [12, 14, 18, 22])
  assert.equal(f.video.loads, 4)
  assert.deepEqual(f.events, [])
  f.emit("loadedmetadata")
  assert.equal(f.video.playbackRate, 1.5)
  assert.equal(f.readies(), 5)
  f.fail()
  assert.deepEqual(reportedAt(f), [["playback_error", "media", "22000"]])
})

test("an early failure reports at once", () => {
  const f = playing()
  f.fail(4.9)
  assert.deepEqual(f.skips, [])
  assert.deepEqual(reportedAt(f), [["playback_error", "media", "4900"]])
})

test("five healthy seconds after a jump renew the sequence", () => {
  const f = playing()
  f.fail(10); f.emit("loadedmetadata")
  f.fail(); f.emit("loadedmetadata")
  f.fail(19); f.emit("loadedmetadata")
  assert.deepEqual(f.skips, [12, 14, 21])
})

test("a seek straight into damage reports before it completes", () => {
  const f = playing()
  f.fail(10); f.emit("loadedmetadata")
  f.seek(60)
  f.fail()
  assert.deepEqual(f.skips, [12])
  assert.deepEqual(reportedAt(f), [["playback_error", "media", "60000"]])
})

test("healthy playback is measured from the latest seek", () => {
  const f = playing()
  f.seek(50)
  f.fail(54)
  assert.deepEqual(f.skips, [])
})

test("never jumps to or past the end of the media", () => {
  const f = playing(12)
  f.fail(10)
  assert.deepEqual(f.skips, [])
  assert.deepEqual(reportedAt(f), [["playback_error", "media", "10000"]])
})

test("never jumps when the duration is not finite", () => {
  const f = playing(Infinity)
  f.fail(10)
  assert.deepEqual(f.skips, [])
  assert.deepEqual(reportedAt(f), [["playback_error", "media", "10000"]])
})

test("decode errors before the reload has metadata still report after four jumps", () => {
  const f = playing()
  f.fail(10)
  for (let i = 0; i < 4; i++) f.fail()
  assert.deepEqual(f.skips, [12, 14, 18, 22])
  assert.deepEqual(reportedAt(f), [["playback_error", "media", "22000"]])
})

test("other error kinds never jump", () => {
  for (const code of [1, 2, 4]) {
    const f = playing()
    f.fail(10, code)
    assert.deepEqual([f.skips, f.events.length], [[], 1])
  }
})

test("a reload that fails reports the jump target, not the reset position", () => {
  const f = playing()
  f.fail(10)
  f.video.error = {code: 2}
  f.emit("error")
  assert.deepEqual(reportedAt(f), [["playback_error", "network", "12000"]])
})

test("destroying during a reload leaves no late effect", () => {
  const f = playing()
  f.fail(10)
  f.controller.destroy()
  f.emit("loadedmetadata")
  f.fail()
  assert.equal(f.readies(), 1)
  assert.deepEqual([f.skips, f.events], [[12], []])
})
