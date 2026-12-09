import test from "node:test"
import assert from "node:assert/strict"
import {connectPlayerDialog} from "../js/music/player/ui/player_dialog.mjs"

function setup() {
  class Node extends EventTarget {
    constructor() { super(); this.dataset = {}; this.hidden = false; this.attrs = {}; this.isConnected = true }
    setAttribute(key, value) { this.attrs[key] = value }
    removeAttribute(key) { delete this.attrs[key] }
    focus() { doc.activeElement = this }
    querySelector(selector) { return nodes[selector] || null }
    querySelectorAll() { return [expand, collapse] }
    getClientRects() { return [1] }
  }
  const doc = new EventTarget()
  doc.defaultView = new EventTarget()
  const host = new Node(), player = new Node(), expand = new Node(), collapse = new Node()
  const nodes = {"#music-player": player, '[data-player-action="expand"]': expand, '[data-player-action="collapse"]': collapse}
  const sibling = {inert: true}, other = {inert: false}
  doc.body = {children: [host, sibling, other]}
  host.parentElement = doc.body
  host.ownerDocument = player.ownerDocument = doc
  return {host, player, expand, collapse, sibling, other, doc}
}

test("dialog collapse returns focus and restores original background inertness", () => {
  const f = setup()
  const dialog = connectPlayerDialog(f.host)
  dialog.expand()
  assert.equal(f.doc.activeElement, f.collapse)
  assert.equal(f.player.attrs.role, "dialog")
  assert.equal(f.other.inert, true)
  dialog.collapse(true)
  assert.equal(f.doc.activeElement, f.expand)
  assert.equal(f.other.inert, false)
  assert.equal(f.sibling.inert, true)
  assert.equal(f.player.attrs.role, "region")
  dialog.destroy()
})

test("destroying an expanded dialog restores inertness and detaches navigation", () => {
  const f = setup()
  let collapsed = 0
  const dialog = connectPlayerDialog(f.host, {onCollapse: () => collapsed++})
  dialog.expand()
  dialog.destroy()
  assert.equal(f.other.inert, false)
  assert.equal(f.sibling.inert, true)
  f.doc.defaultView.dispatchEvent(new Event("phx:page-loading-start"))
  assert.equal(collapsed, 1)
})

test("a downward swipe collapses the expanded player unless it starts where it should not", () => {
  const swipe = (f, {from = [100, 100], to = [105, 200], touches = 1} = {}) => {
    const start = new Event("touchstart")
    start.touches = Array.from({length: touches}, () => ({clientX: from[0], clientY: from[1]}))
    f.player.dispatchEvent(start)
    const end = new Event("touchend")
    end.changedTouches = [{clientX: to[0], clientY: to[1]}]
    f.player.dispatchEvent(end)
  }
  const expanded = f => f.player.dataset.expanded === "true"
  const open = (f, change = () => {}) => {
    const dialog = connectPlayerDialog(f.host)
    dialog.expand()
    change()
    return dialog
  }
  let f = setup()
  open(f)
  swipe(f, {to: [105, 150]})
  assert.equal(expanded(f), true, "too short")
  swipe(f, {to: [220, 190]})
  assert.equal(expanded(f), true, "more horizontal than vertical")
  f.player.closest = selector => selector.includes("range") ? {} : null
  swipe(f)
  delete f.player.closest
  assert.equal(expanded(f), true, "starts on the seek bar")
  swipe(f, {touches: 2})
  assert.equal(expanded(f), true, "multi-touch")
  f = setup(); open(f, () => { f.player.dataset.queueOpen = "true" })
  swipe(f)
  assert.equal(expanded(f), true, "queue open")
  f = setup(); open(f, () => { f.player.scrollTop = 40 })
  swipe(f)
  assert.equal(expanded(f), true, "scrolled content")
  f = setup(); open(f)
  swipe(f)
  assert.equal(expanded(f), false)
  assert.equal(f.doc.activeElement, f.expand)
})
