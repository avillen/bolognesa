import test from "node:test"
import assert from "node:assert/strict"
import {bestCandidate, entryCandidate, fallback, keepsCaretArrow, moveFocus, sectionPath, sidebarStep} from "../js/shared/spatial_navigation.mjs"

const rect = (left, top, width = 100, height = 150) => ({left, top, width, height, right: left + width, bottom: top + height})
const at = (name, ...box) => ({element: name, rect: rect(...box)})

// Two rows of three posters, 20px apart.
const grid = [0, 1].flatMap(row => [0, 1, 2].map(column => at(`r${row}c${column}`, 300 + column * 120, row * 170)))
const origin = name => grid.find(({element}) => element === name).rect

test("Up and Down stay in the same column and Left and Right in the same row", () => {
  assert.equal(bestCandidate(origin("r0c1"), grid, "down").element, "r1c1")
  assert.equal(bestCandidate(origin("r1c2"), grid, "up").element, "r0c2")
  assert.equal(bestCandidate(origin("r1c1"), grid, "left").element, "r1c0")
  assert.equal(bestCandidate(origin("r0c1"), grid, "right").element, "r0c2")
})

test("only candidates strictly in the pressed direction count", () => {
  assert.equal(bestCandidate(origin("r1c0"), grid, "left"), undefined)
  assert.equal(bestCandidate(origin("r1c1"), grid, "down"), undefined)
})

test("a nearer candidate in another column loses to one in the same column", () => {
  const candidates = [at("aside", 500, 160), at("below", 0, 400)]
  assert.equal(bestCandidate(rect(0, 0), candidates, "down").element, "below")
  assert.equal(bestCandidate(rect(0, 0), [at("aside", 500, 160), at("farther", 700, 160)], "down").element, "aside")
})

test("recent album cards move card to card at the same level and Down reaches the card's own action", () => {
  const cards = [0, 1].flatMap(index => [at(`heading${index}`, index * 320, 0, 300, 200), at(`action${index}`, index * 320 + 10, 260, 120, 40)])
  assert.equal(bestCandidate(cards[0].rect, cards, "right").element, "heading1")
  assert.equal(bestCandidate(cards[1].rect, cards, "right").element, "action1")
  assert.equal(bestCandidate(cards[0].rect, cards, "down").element, "action0")
  assert.equal(bestCandidate(cards[3].rect, cards, "left").element, "action0")
})

test("the sidebar steps linearly and stops at both ends", () => {
  const items = ["home", "movies", "about"].map(element => ({element}))
  assert.equal(sidebarStep(items, "movies", "down").element, "about")
  assert.equal(sidebarStep(items, "movies", "up").element, "home")
  assert.equal(sidebarStep(items, "about", "down"), undefined)
  assert.equal(sidebarStep(items, "home", "up"), undefined)
})

test("entering a zone prefers its last focus, then the current page, then the first candidate on screen", () => {
  const viewport = {width: 1000, height: 600}
  const candidates = [at("tabs", 0, -400), at("visible", 0, 100), at("below", 0, 900)]
  assert.equal(entryCandidate({remembered: candidates[2], current: candidates[0], candidates, viewport}).element, "below")
  assert.equal(entryCandidate({current: candidates[0], candidates, viewport}).element, "tabs")
  assert.equal(entryCandidate({candidates, viewport}).element, "visible")
  assert.equal(entryCandidate({candidates: [candidates[2]], viewport}).element, "below")
  assert.equal(entryCandidate({candidates: [], viewport}), undefined)
})

test("pages without a current sidebar link enter on the link for their section", () => {
  const viewport = {width: 1000, height: 600}
  const candidates = [{...at("home", 0, 0), path: "/"}, {...at("movies", 0, 50), path: "/movies"}, {...at("series", 0, 100), path: "/series"}]
  assert.equal(entryCandidate({pathname: "/movies/1", candidates, viewport}).element, "movies")
  assert.equal(entryCandidate({pathname: "/series", candidates, viewport}).element, "series")
  assert.equal(entryCandidate({current: candidates[2], pathname: "/movies", candidates, viewport}).element, "series")
  assert.equal(entryCandidate({remembered: candidates[0], pathname: "/movies", candidates, viewport}).element, "home")
  assert.equal(entryCandidate({pathname: "/about", candidates, viewport}).element, "home")
  assert.equal(sectionPath("/movies/1"), "/movies")
  assert.equal(sectionPath("/"), null)
})

test("text fields keep the arrows only while the caret can move; Up and Down always leave a single-line field", () => {
  const input = (start, end = start, value = "abc") => ({selectionStart: start, selectionEnd: end, value,
    matches: selector => selector.startsWith("input")})
  assert.ok(!keepsCaretArrow(input(0), "ArrowUp"))
  assert.ok(!keepsCaretArrow(input(1), "ArrowDown"))
  assert.ok(!keepsCaretArrow(input(0), "ArrowLeft"))
  assert.ok(keepsCaretArrow(input(1), "ArrowLeft"))
  assert.ok(keepsCaretArrow(input(1), "ArrowRight"))
  assert.ok(!keepsCaretArrow(input(3), "ArrowRight"))
  assert.ok(keepsCaretArrow(input(0, 3), "ArrowLeft"))
  assert.ok(keepsCaretArrow(input(0, 3), "ArrowRight"))
  assert.ok(!keepsCaretArrow(input(null), "ArrowLeft"))
  const textarea = {matches: selector => selector.startsWith("textarea")}
  assert.ok(keepsCaretArrow(textarea, "ArrowUp"))
  assert.ok(keepsCaretArrow(textarea, "ArrowLeft"))
  assert.ok(!keepsCaretArrow({matches: () => false}, "ArrowLeft"))
  assert.ok(!keepsCaretArrow(null, "ArrowLeft"))
})

test("only Left from the content and Right from the sidebar cross zones; Up and Down at the content's ends scroll", () => {
  assert.equal(fallback("content", "left"), "sidebar")
  assert.equal(fallback("sidebar", "right"), "content")
  assert.equal(fallback("content", "down"), "scroll")
  assert.equal(fallback("content", "up"), "scroll")
  assert.equal(fallback("content", "right"), null)
  assert.equal(fallback("sidebar", "down"), null)
  assert.equal(fallback("sidebar", "left"), null)
  assert.equal(fallback(undefined, "down"), null)
})

// A minimal DOM: zones hold elements, which know their zone, box and current-page state.
function page() {
  const focused = []
  const zone = (name, elements = []) => ({dataset: {navZone: name}, elements, contains: element => element.zone === name,
    querySelectorAll: () => zone.all.filter(element => element.zone === name)})
  const element = (name, zoneName, box, {current = false, inside} = {}) => ({
    name, zone: zoneName, inside, getBoundingClientRect: () => box, checkVisibility: () => true,
    matches: selector => selector === '[aria-current="page"]' && current,
    closest: selector => selector === "[data-nav-zone]" ? zones[zoneName] : null,
    contains(other) { return other === this || other.inside === this },
    focus() { document.activeElement = this; focused.push(name) }, scrollIntoView() {},
  })
  const zones = {sidebar: zone("sidebar"), content: zone("content")}
  const frame = element("frame", "content", rect(300, 0, 800, 450))
  zone.all = [
    element("home", "sidebar", rect(0, 0, 200, 40)), element("movies", "sidebar", rect(0, 50, 200, 40), {current: true}),
    frame, element("video", "content", rect(300, 0, 800, 450), {inside: frame}), element("next", "content", rect(300, 500)),
  ]
  const document = {activeElement: null, querySelectorAll: () => [],
    querySelector: selector => Object.values(zones).find(({dataset}) => selector.includes(`"${dataset.navZone}"`))}
  const window = {document, location: {pathname: "/movies/1"}, innerWidth: 1280, innerHeight: 720, matchMedia: () => ({matches: true}), scrollBy() {}}
  const byName = name => zone.all.find(element => element.name === name)
  return {window, document, focused, byName, frame}
}

test("leaving the video frame skips the video inside it, and Left from the content enters the current page", () => {
  const {window, document, focused, byName, frame} = page()
  document.activeElement = frame
  moveFocus(window, "down", {exclude: frame})
  assert.deepEqual(focused, ["next"])
  moveFocus(window, "left")
  assert.deepEqual(focused, ["next", "movies"])
  // Without a remembered element (no focusin listener here), the content's first candidate on screen.
  moveFocus(window, "right")
  assert.deepEqual(focused, ["next", "movies", "frame"])
  document.activeElement = byName("home")
  moveFocus(window, "up")
  assert.equal(document.activeElement, byName("home"))
  moveFocus(window, "down")
  assert.equal(document.activeElement, byName("movies"))
  moveFocus(window, "down")
  assert.equal(document.activeElement, byName("movies"))
})

test("with nothing focused the arrows start in the page content", () => {
  const {window, document, byName} = page()
  document.activeElement = {closest: () => null}
  moveFocus(window, "down")
  assert.equal(document.activeElement, byName("frame"))
})
