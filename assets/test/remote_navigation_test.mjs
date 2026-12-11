import test from "node:test"
import assert from "node:assert/strict"
import {isEditable, scrollPage} from "../js/shared/dom.mjs"
import {backAction, isBackKey, keepsNativeArrow, tvQuery} from "../js/shared/remote_navigation.mjs"
import {readFile} from "node:fs/promises"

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

test("sliders keep Left/Right and Up/Down still navigate; selects navigate on every axis", () => {
  const range = {matches: selector => selector === 'input[type="range"]'}
  assert.ok(keepsNativeArrow(range, "ArrowLeft"))
  assert.ok(keepsNativeArrow(range, "ArrowRight"))
  assert.ok(!keepsNativeArrow(range, "ArrowDown"))
  const select = {tagName: "SELECT", matches: () => false}
  assert.ok(!keepsNativeArrow(select, "ArrowDown"))
  assert.ok(!keepsNativeArrow(select, "ArrowRight"))
  assert.ok(!keepsNativeArrow({tagName: "A", matches: () => false}, "ArrowLeft"))
})

test("a real Escape is left to native dialogs and to overlays with their own Escape binding", () => {
  assert.equal(backAction({escape: true, modalDialog: {}}), "native")
  assert.equal(backAction({escape: true, ariaModal: {}}), "native")
  assert.equal(backAction({escape: false, ariaModal: {}}), "native")
  assert.equal(backAction({escape: true, tv: true}), "history")
})

test("Up and Down scroll most of a screen; Left and Right never scroll", () => {
  const scrolls = []
  const window = {innerHeight: 1000, matchMedia: () => ({matches: true}), scrollBy: options => scrolls.push(options)}
  scrollPage(window, "down")
  scrollPage(window, "up")
  scrollPage(window, "left")
  assert.deepEqual(scrolls, [{top: 800, behavior: "auto"}, {top: -800, behavior: "auto"}])
})

test("the TV media query matches the tv custom variant in the stylesheet", async () => {
  const css = await readFile(new URL("../css/app.css", import.meta.url), "utf8")
  const variant = css.match(/@custom-variant tv \((@media .*)\);/)
  assert.ok(variant, "app.css defines the tv custom variant")
  assert.equal(variant[1], `@media (${tvQuery}) or ((width: 1280px) and (height: 720px))`)
})
