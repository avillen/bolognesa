import {isModal, scrollPage} from "./dom.mjs"
import {keepsNativeArrow} from "./remote_navigation.mjs"

// Arrow navigation by zones (decision 0035): the sidebar and the page content, marked `data-nav-zone`.
const directions = {ArrowLeft: "left", ArrowRight: "right", ArrowUp: "up", ArrowDown: "down"}
const focusable = 'a[href], button, input:not([type="hidden"]), select, textarea, summary, [tabindex]:not([tabindex="-1"])'
// Single-line fields with a caret; buttons, checkboxes and sliders navigate like links.
const singleLine = 'input:not([type="button"], [type="submit"], [type="reset"], [type="checkbox"], [type="radio"], ' +
  '[type="range"], [type="file"], [type="color"], [type="image"])'
// The last element focused in each zone, by zone name: LiveView may replace the zone elements themselves.
const remembered = new Map()

/** How far `rect` lies beyond `origin` in `dir`; negative when it is not that way. */
export function gap(origin, rect, dir) {
  if (dir === "left") return origin.left - rect.right
  if (dir === "right") return rect.left - origin.right
  if (dir === "up") return origin.top - rect.bottom
  return rect.top - origin.bottom
}

/**
 * The candidate an arrow moves to inside a zone: only those strictly in `dir`, first those sharing
 * the origin's row (Left/Right) or column (Up/Down), then the nearest, then the best aligned.
 */
export function bestCandidate(origin, candidates, dir) {
  const [start, end] = dir === "up" || dir === "down" ? ["left", "right"] : ["top", "bottom"]
  const center = rect => (rect[start] + rect[end]) / 2
  return candidates.map(candidate => ({
    candidate,
    distance: gap(origin, candidate.rect, dir),
    apart: candidate.rect[end] <= origin[start] || candidate.rect[start] >= origin[end],
    offset: Math.abs(center(candidate.rect) - center(origin)),
  })).filter(({distance}) => distance > -1) // a pixel of slack for subpixel layout between touching neighbours
    .sort((a, b) => a.apart - b.apart || a.distance - b.distance || a.offset - b.offset)[0]?.candidate
}

/** Up/Down in the sidebar go to the previous or next item and stop at both ends. */
export function sidebarStep(candidates, element, dir) {
  const index = candidates.findIndex(candidate => candidate.element === element)
  return candidates[index + (dir === "up" ? -1 : 1)]
}

/**
 * Whether an arrow stays in a text field to move its caret. Textareas and editable regions keep
 * every arrow. Single-line fields keep Left/Right only while the caret can still move that way,
 * and never Up/Down, so a remote always gets out; without a selection API (email) they keep none.
 */
export function keepsCaretArrow(element, key) {
  if (element?.matches?.('textarea, [contenteditable]:not([contenteditable="false"])')) return true
  if (!element?.matches?.(singleLine) || (key !== "ArrowLeft" && key !== "ArrowRight")) return false
  const {selectionStart: start, selectionEnd: end, value} = element
  if (start == null) return false
  if (start !== end) return true
  return key === "ArrowLeft" ? start > 0 : end < value.length
}

/** The sidebar path a page belongs to, its first path segment: /movies/1 belongs to /movies; the home page to none. */
export function sectionPath(pathname) {
  const segment = pathname.split("/")[1]
  return segment ? `/${segment}` : null
}

/**
 * Where entering a zone lands: its last focused element, the sidebar's current page, the sidebar
 * link for the page's section (`pathname`, for pages without a current link), then the first one on screen.
 */
export function entryCandidate({remembered, current, pathname, candidates, viewport}) {
  const onScreen = ({rect}) => rect.bottom > 0 && rect.top < viewport.height && rect.right > 0 && rect.left < viewport.width
  const section = pathname && sectionPath(pathname)
  return remembered || current || (section && candidates.find(({path}) => path === section)) ||
    candidates.find(onScreen) || candidates[0]
}

/** What an arrow does once its zone has nothing that way: enter the other zone, scroll the page, or nothing. */
export function fallback(zone, dir) {
  if (zone === "sidebar" && dir === "right") return "content"
  if (zone === "content" && dir === "left") return "sidebar"
  if (zone === "content" && (dir === "up" || dir === "down")) return "scroll"
  return null
}

function shown(element) {
  if (element.checkVisibility) return element.checkVisibility({visibilityProperty: true, checkVisibilityCSS: true})
  return element.getClientRects().length > 0
}

function inClosedDetails(element) {
  const details = element.closest("details:not([open])")
  return Boolean(details) && element !== details.querySelector(":scope > summary")
}

/** Visible, enabled focusables in `scope`, in reading order, outside `exclude`. */
function candidates(scope, exclude) {
  return [...scope.querySelectorAll(focusable)]
    .filter(element => !element.matches(":disabled") && !element.closest("[inert]") && !inClosedDetails(element) &&
      !exclude?.contains(element) && shown(element))
    .map(element => ({element, rect: element.getBoundingClientRect(), path: element.pathname}))
}

/** A modal dialog, or the open menu holding focus, is its own zone; otherwise the marked zone around focus. */
function zoneOf(document, active) {
  const dialog = [...document.querySelectorAll("dialog[open]")].filter(isModal).pop()
  if (dialog) return {scope: dialog}
  const menu = active?.closest?.("details[open]")
  // On its own summary an open details is still a stop in its zone, so a synopsis never traps the arrows.
  if (menu && active !== menu.querySelector(":scope > summary")) return {scope: menu}
  const zone = active?.closest?.("[data-nav-zone]")
  return zone && {scope: zone, name: zone.dataset.navZone}
}

function focus(window, element) {
  element.focus({preventScroll: true})
  const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches
  element.scrollIntoView({block: "nearest", inline: "nearest", behavior: reduce ? "auto" : "smooth"})
}

function enter(window, scope, name) {
  if (!scope) return
  const found = candidates(scope)
  const target = entryCandidate({
    remembered: found.find(({element}) => element === remembered.get(name)),
    current: name === "sidebar" && found.find(({element}) => element.matches('[aria-current="page"]')),
    pathname: name === "sidebar" && window.location.pathname,
    candidates: found,
    viewport: {width: window.innerWidth, height: window.innerHeight},
  })
  if (target) focus(window, target.element)
}

/** Moves focus one step in `dir` from the focused element; `exclude` drops a subtree, such as the video frame, from the search. */
export function moveFocus(window, dir, {exclude} = {}) {
  const {document} = window
  const active = document.activeElement
  const zone = zoneOf(document, active)
  const byName = name => document.querySelector(`[data-nav-zone="${name}"]`)
  // Nothing focused, or focus outside every zone (the brand link): the arrows start in the page content.
  if (!zone) return enter(window, byName("content"), "content")
  if (!zone.scope.contains(active)) return enter(window, zone.scope, zone.name)
  const found = candidates(zone.scope, exclude)
  const target = zone.name === "sidebar"
    ? (dir === "up" || dir === "down") && sidebarStep(found, active, dir)
    : bestCandidate(active.getBoundingClientRect(), found, dir)
  if (target) return focus(window, target.element)
  const next = fallback(zone.name, dir)
  if (next === "scroll") scrollPage(window, dir)
  else if (next) enter(window, byName(next), next)
}

/** Moves focus with the arrow keys, for keyboards and TV remotes. */
export function connectSpatialNavigation(window) {
  const {document} = window
  const onFocusin = ({target}) => {
    const zone = target.closest?.("[data-nav-zone]")
    if (zone) remembered.set(zone.dataset.navZone, target)
  }
  const onKeydown = event => {
    const dir = directions[event.key]
    const active = document.activeElement
    // The video player's own controls keep their arrows; page_hotkeys.mjs handles its frame.
    if (!dir || event.defaultPrevented || event.ctrlKey || event.metaKey || event.altKey || document.fullscreenElement ||
      keepsNativeArrow(active, event.key) || keepsCaretArrow(active, event.key) || active?.closest?.("[data-captures-arrows]")) return
    event.preventDefault()
    moveFocus(window, dir)
  }
  document.addEventListener("focusin", onFocusin)
  window.addEventListener("keydown", onKeydown)
  return () => {
    document.removeEventListener("focusin", onFocusin)
    window.removeEventListener("keydown", onKeydown)
  }
}
