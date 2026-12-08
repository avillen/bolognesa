import test from "node:test"
import assert from "node:assert/strict"
import {backAction, isBackKey, isEditable} from "../js/shared/remote_navigation.mjs"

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
  assert.equal(backAction({escape: false}), "history")
})

test("a real Escape is left to native dialogs and to overlays with their own Escape binding", () => {
  assert.equal(backAction({escape: true, modalDialog: {}}), "native")
  assert.equal(backAction({escape: true, ariaModal: {}}), "native")
  assert.equal(backAction({escape: false, ariaModal: {}}), "native")
  assert.equal(backAction({escape: true}), "history")
})
