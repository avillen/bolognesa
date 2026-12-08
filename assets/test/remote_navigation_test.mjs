import test from "node:test"
import assert from "node:assert/strict"
import {backAction, connectRemoteNavigation, isBackKey, isEditable, keepsNativeArrow, notargetScroll} from "../js/shared/remote_navigation.mjs"

test("remote Back keys are recognized across TV platforms", () => {
  for (const key of ["Backspace", "Escape", "BrowserBack", "GoBack"]) assert.ok(isBackKey({key}))
  assert.ok(isBackKey({key: "Unidentified", keyCode: 461}))
  assert.ok(isBackKey({key: "XF86Back", keyCode: 10009}))
  assert.ok(!isBackKey({key: "Enter", keyCode: 13}))
})

test("Back never leaves a field being typed in", () => {
  const field = {closest: selector => selector.includes("input") ? field : null}
  assert.ok(isEditable(field))
  assert.ok(!isEditable({closest: () => null}))
  assert.ok(!isEditable(null))
})

test("Back closes what is open before going back", () => {
  assert.equal(backAction({escape: false, modalDialog: {}}), "close-dialog")
  assert.equal(backAction({escape: false, menu: {}}), "close-menu")
  assert.equal(backAction({escape: false, captured: {}}), "release")
  assert.equal(backAction({escape: false, menu: {}, captured: {}}), "close-menu")
  assert.equal(backAction({escape: false, tv: true}), "history")
})

test("with nothing open, only TV screens go back a page", () => {
  assert.equal(backAction({escape: true, tv: false}), "native")
  assert.equal(backAction({escape: false, tv: false}), "native")
  assert.equal(backAction({escape: false, menu: {}, tv: false}), "close-menu")
  assert.equal(backAction({escape: false, captured: {}, tv: false}), "release")
})

test("sliders keep Left/Right and selects keep Up/Down; the other axis still navigates", () => {
  const range = {matches: selector => selector === 'input[type="range"]'}
  assert.ok(keepsNativeArrow(range, "ArrowLeft"))
  assert.ok(keepsNativeArrow(range, "ArrowRight"))
  assert.ok(!keepsNativeArrow(range, "ArrowDown"))
  const select = {tagName: "SELECT", matches: () => false}
  assert.ok(keepsNativeArrow(select, "ArrowUp"))
  assert.ok(!keepsNativeArrow(select, "ArrowRight"))
  assert.ok(!keepsNativeArrow({tagName: "A", matches: () => false}, "ArrowLeft"))
})

test("a real Escape is left to native dialogs and to overlays with their own Escape binding", () => {
  assert.equal(backAction({escape: true, modalDialog: {}}), "native")
  assert.equal(backAction({escape: true, ariaModal: {}}), "native")
  assert.equal(backAction({escape: false, ariaModal: {}}), "native")
  assert.equal(backAction({escape: true, tv: true}), "history")
})

test("the page scrolls only when the document has nothing further up or down", () => {
  assert.equal(notargetScroll({atDocument: true, dir: "down", height: 1000}), 800)
  assert.equal(notargetScroll({atDocument: true, dir: "up", height: 1000}), -800)
  assert.equal(notargetScroll({atDocument: true, dir: "left", height: 1000}), 0)
  assert.equal(notargetScroll({atDocument: false, dir: "down", height: 1000}), 0)
})

test("a search from a scrolled-away focus starts at the focused element", () => {
  const focused = {getSpatialNavigationContainer: () => "container", spatialNavigationSearch: dir => `target ${dir}`}
  const window = {document: {activeElement: focused, addEventListener() {}}, addEventListener() {}}
  connectRemoteNavigation(window)
  assert.equal(window.getSpatialNavigationContainer(), "container")
  assert.equal(window.spatialNavigationSearch("up"), "target up")
})
