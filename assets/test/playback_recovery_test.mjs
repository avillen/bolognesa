import test from "node:test"
import assert from "node:assert/strict"
import {createPlaybackRecovery} from "../js/video/player/playback_recovery.mjs"

function setup(data = {}) {
  const video = new EventTarget()
  Object.assign(video, {currentTime: 0, duration: 1000, paused: true, ended: false,
    play() { this.paused = false; this.dispatchEvent(new Event("play")); return Promise.resolve() },
    pause() { this.paused = true; this.dispatchEvent(new Event("pause")) },
  })
  const el = {dataset: {recoveryScope: "1:movie:2", fileId: "3", src: "/media/3", autoplay: "true", ...data}}
  const events = [], reports = []
  const recovery = createPlaybackRecovery({el, video, pushEvent: (...args) => events.push(args),
    diagnostics: {report: kind => reports.push(kind)}})
  return {video, el, events, reports, recovery}
}

// Plays to `seconds`, then loses the source as a playback error does, keeping the hook mounted.
function interrupt(f, seconds, paused = false) {
  f.recovery.source(); f.recovery.ready()
  f.video.currentTime = seconds
  if (paused) f.video.pause()
  f.recovery.beforeSourceChange()
  f.video.currentTime = 0
  f.recovery.beforeSourceChange()
}

test("a fresh player sends no start hint", () => {
  assert.equal(setup().recovery.initial(), null)
})

test("same-file retry restores the in-memory position without remounting the player", () => {
  for (const delivery of ["direct", "hls"]) {
    const f = setup()
    interrupt(f, 400)
    assert.deepEqual(f.recovery.initial(), {position_ms: 400000, paused: false})
    // The retried attempt renegotiates with the position as its hint, so HLS starts there.
    if (delivery === "hls") Object.assign(f.el.dataset, {sessionId: "retry", offsetMs: "400000", durationMs: "1000000"})
    assert.equal(f.recovery.source({retry: true}), true)
    if (delivery === "hls") f.video.fileTimeline = {offset: 400}
    f.recovery.ready()
    assert.equal((f.video.fileTimeline?.offset || 0) + f.video.currentTime, 400)
    assert.equal(f.video.paused, false)
    assert.deepEqual(f.reports, ["restored"])
    f.recovery.destroy()
  }
})

test("a paused retry stays paused and later deliberate seeks do not reinstate it", () => {
  const f = setup()
  interrupt(f, 400, true)
  Object.assign(f.el.dataset, {sessionId: "retry", offsetMs: "400000", durationMs: "1000000", autoplay: "false"})
  f.recovery.source({retry: true})
  f.video.fileTimeline = {offset: 400}
  f.recovery.ready()
  assert.equal(f.video.paused, true)
  f.recovery.beforeSourceChange()
  f.el.dataset.offsetMs = "600000"
  assert.equal(f.recovery.source(), true)
  f.recovery.ready()
  assert.deepEqual(f.reports, ["restored"])
  f.recovery.destroy()
})

test("a refused hint plays the server offset with its default intent", () => {
  const f = setup()
  interrupt(f, 400)
  Object.assign(f.el.dataset, {sessionId: "zero", offsetMs: "0", durationMs: "1000000", autoplay: "true"})
  assert.equal(f.recovery.source({retry: true}), true)
  f.recovery.ready()
  assert.deepEqual(f.reports, ["restore_failed"])
  assert.equal(f.video.paused, false)
  f.recovery.destroy()
})

test("rejected autoplay of a restored stream leaves controls usable", async () => {
  const f = setup()
  interrupt(f, 400)
  Object.assign(f.el.dataset, {sessionId: "retry", offsetMs: "400000", durationMs: "1000000"})
  f.video.play = () => Promise.reject(new Error("NotAllowedError"))
  f.recovery.source({retry: true})
  f.recovery.ready()
  await new Promise(setImmediate)
  assert.deepEqual(f.reports, ["restored", "autoplay_blocked"])
  f.recovery.destroy()
})

test("a rejected direct restore reports the failure and still permits playback", () => {
  const f = setup()
  interrupt(f, 812)
  Object.defineProperty(f.video, "currentTime", {get: () => 0, set() { throw Error("not seekable") }})
  f.recovery.source({retry: true}); f.recovery.ready()
  assert.deepEqual(f.reports, ["restore_failed"])
  assert.equal(f.video.paused, false)
  f.recovery.destroy()
})

test("ended playback and other files or viewers never inherit the position", () => {
  const f = setup()
  interrupt(f, 812)
  for (const data of [{fileId: "9"}, {recoveryScope: "2:movie:2"}]) {
    Object.assign(f.el.dataset, data)
    assert.equal(f.recovery.initial(), null)
  }
  const ended = setup()
  ended.recovery.source(); ended.recovery.ready()
  ended.video.currentTime = 999
  ended.video.ended = true
  ended.video.dispatchEvent(new Event("ended"))
  assert.equal(ended.recovery.initial(), null)
})

test("switching episodes does not carry the outgoing position into the next one", () => {
  const f = setup()
  f.recovery.source(); f.recovery.ready()
  f.video.currentTime = 812
  f.el.dataset.recoveryScope = "1:episode:99"
  f.recovery.beforeSourceChange()
  f.video.currentTime = 0
  f.recovery.source(); f.recovery.ready()
  assert.equal(f.video.currentTime, 0)
  assert.deepEqual(f.reports, [])
  f.recovery.destroy()
})

test("checking suspends saving so clearing the element cannot record startup zero", () => {
  const f = setup()
  f.recovery.source(); f.recovery.ready()
  f.video.currentTime = 400
  f.video.pause()
  f.recovery.suspend()
  f.video.currentTime = 0
  f.video.dispatchEvent(new Event("pause"))
  f.recovery.beforeSourceChange()
  assert.deepEqual(f.recovery.initial(), {position_ms: 400000, paused: true})
  f.recovery.destroy()
})
