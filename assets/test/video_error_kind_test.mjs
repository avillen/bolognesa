import test from "node:test"
import assert from "node:assert/strict"
import {hlsErrorKind, mediaErrorKind} from "../js/video/player/controllers/error_kind.mjs"

test("maps media element error codes, treating source-not-supported as unknown", () => {
  assert.equal(mediaErrorKind({code: 3}), "media")
  assert.equal(mediaErrorKind({code: 2}), "network")
  assert.equal(mediaErrorKind({code: 1}), "aborted")
  assert.equal(mediaErrorKind({code: 4}), "unknown")
  assert.equal(mediaErrorKind(null), "unknown")
})

test("maps fatal hls.js error types and ignores anything else", () => {
  assert.equal(hlsErrorKind({type: "mediaError"}), "media")
  assert.equal(hlsErrorKind({type: "networkError"}), "network")
  assert.equal(hlsErrorKind({type: "otherError"}), "unknown")
  assert.equal(hlsErrorKind(undefined), "unknown")
})
