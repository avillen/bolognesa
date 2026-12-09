// TV remotes send Backspace, Escape or BrowserBack; webOS uses key code 461 and Tizen 10009.
const backKeys = new Set(["Backspace", "Escape", "BrowserBack", "GoBack"])
const backKeyCodes = new Set([461, 10009])

// Same query as the `tv` custom variant in assets/css/app.css; keep both in step.
export const tvQuery = "(hover: none) and (min-width: 1280px)"

/**
 * Whether an arrow key keeps its native behaviour instead of spatial navigation: a slider
 * moves with Left/Right and a select changes with Up/Down. The other axis still leaves
 * them, so a remote never gets stuck.
 */
export function keepsNativeArrow(element, key) {
  if (element?.matches?.('input[type="range"]')) return key === "ArrowLeft" || key === "ArrowRight"
  if (element?.tagName === "SELECT") return key === "ArrowUp" || key === "ArrowDown"
  return false
}

export function isBackKey({key, keyCode}) {
  return backKeys.has(key) || backKeyCodes.has(keyCode)
}

export function isEditable(element) {
  return Boolean(element?.closest?.("input, textarea, select, [contenteditable]"))
}

/**
 * What a Back press does once no Escape handler took it, innermost first: close what is open,
 * release the element that captures the arrows (the video player), or on TV screens go back
 * in history. "native" leaves the key to the browser or to the overlay's own Escape binding.
 */
export function backAction({escape, modalDialog, ariaModal, menu, captured, tv}) {
  if (modalDialog) return escape ? "native" : "close-dialog"
  if (ariaModal) return "native"
  if (menu) return "close-menu"
  if (captured) return "release"
  // Desktop and mobile keep today's Escape and Backspace; only TV screens go back a page.
  return tv ? "history" : "native"
}

/**
 * How far to scroll when the arrows find nothing else to focus. Only the document's own
 * `navnotarget` counts: an inner container's still lets the polyfill try outside it.
 */
export function notargetScroll({atDocument, dir, height}) {
  if (!atDocument || (dir !== "up" && dir !== "down")) return 0
  return (dir === "up" ? -0.8 : 0.8) * height
}

/** The page scroll that stands in for a focus move when there is nothing left to focus. */
export function scrollPage(window, dir, atDocument = true) {
  const top = notargetScroll({atDocument, dir, height: window.innerHeight})
  if (top) window.scrollBy({top, behavior: window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"})
}

function isModal(dialog) {
  try { return dialog.matches(":modal") } catch { return false }
}

/** Makes the remote's Back key close the open dialog or menu first, then go back a page on TV screens. */
export function connectRemoteNavigation(window) {
  const {document} = window
  const onKeydown = event => {
    // Synthetic Escapes dispatched below reach this listener too; only real presses count.
    if (!event.isTrusted || !isBackKey(event) || event.defaultPrevented ||
      event.ctrlKey || event.metaKey || event.altKey) return
    const active = document.activeElement
    if (isEditable(active)) return
    if (document.fullscreenElement) { document.exitFullscreen?.(); return }
    const escape = event.key === "Escape"
    if (!escape) {
      event.preventDefault()
      // Existing Escape bindings (music menus and player, LiveView phx-key) close their own overlays.
      const synthetic = new window.KeyboardEvent("keydown", {key: "Escape", code: "Escape", bubbles: true, cancelable: true})
      if (!(active || document.body).dispatchEvent(synthetic)) return
    }
    const modalDialog = [...document.querySelectorAll("dialog[open]")].find(isModal)
    const menu = active?.closest?.("details[open]")
    const captured = active?.closest?.("[data-captures-arrows]")
    const action = backAction({escape, modalDialog, ariaModal: document.querySelector('[aria-modal="true"]'), menu, captured,
      tv: window.matchMedia(tvQuery).matches})
    if (action === "native") return
    event.preventDefault()
    if (action === "close-dialog") modalDialog.close()
    else if (action === "close-menu") { menu.open = false; menu.querySelector("summary")?.focus() }
    else if (action === "release") active.blur()
    else window.history.back()
  }
  // Registered before the polyfill's window listener (added on load), so stopping here keeps it from navigating.
  const onArrow = event => {
    if (keepsNativeArrow(event.target, event.key)) event.stopImmediatePropagation()
  }
  const onNoTarget = event => scrollPage(window, event.detail.dir, event.target === document.documentElement)
  // The polyfill searches from `window` once the focused element is scrolled out of view,
  // but only defines these on elements, so it would throw and the arrows would stop working.
  window.getSpatialNavigationContainer = () => document.activeElement.getSpatialNavigationContainer()
  window.spatialNavigationSearch = (dir, options) => document.activeElement.spatialNavigationSearch(dir, options)
  document.addEventListener("navnotarget", onNoTarget)
  window.addEventListener("keydown", onArrow)
  window.addEventListener("keydown", onKeydown)
  return () => {
    document.removeEventListener("navnotarget", onNoTarget)
    window.removeEventListener("keydown", onArrow)
    window.removeEventListener("keydown", onKeydown)
  }
}
