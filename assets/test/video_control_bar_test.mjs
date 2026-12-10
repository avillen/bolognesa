import test from "node:test"
import assert from "node:assert/strict"
import {focusedControlsFeature} from "../js/video/player/ui/player_frame/control_bar.mjs"

const tick = () => new Promise(resolve => setTimeout(resolve))

test("keyboard focus inside the skin holds the controls shown until it leaves", async () => {
  let focusVisible = null, locks = 0, attached = false
  const container = Object.assign(new EventTarget(), {querySelector: () => focusVisible})
  const native = {name: "controls", attach() { attached = true }}
  const controller = new AbortController()
  focusedControlsFeature(native).attach({
    target: {container},
    signal: controller.signal,
    get: () => ({requestControlsLock: () => { locks++; return () => { locks-- } }}),
  })
  assert.equal(attached, true)

  // A clicked button is focused but not focus-visible: the controls may still hide.
  container.dispatchEvent(new Event("focusin"))
  assert.equal(locks, 0)
  focusVisible = {}
  container.dispatchEvent(new Event("focusin"))
  container.dispatchEvent(new Event("focusin"))
  assert.equal(locks, 1)

  focusVisible = null
  container.dispatchEvent(new Event("focusout"))
  await tick()
  assert.equal(locks, 0)

  focusVisible = {}
  container.dispatchEvent(new Event("focusin"))
  controller.abort()
  assert.equal(locks, 0)
})
