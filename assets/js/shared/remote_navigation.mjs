// TV remotes send Backspace, Escape or BrowserBack; webOS uses key code 461 and Tizen 10009.
const backKeys = new Set(["Backspace", "Escape", "BrowserBack", "GoBack"])
const backKeyCodes = new Set([461, 10009])

export function isBackKey({key, keyCode}) {
  return backKeys.has(key) || backKeyCodes.has(keyCode)
}

export function isEditable(element) {
  return Boolean(element?.closest?.("input, textarea, select, [contenteditable]"))
}

/**
 * What a Back press does once no Escape handler took it, innermost first: close what is open,
 * release the element that captures the arrows (the video player), or go back in history.
 * "native" leaves a real Escape to the browser or to the overlay's own Escape binding.
 */
export function backAction({escape, modalDialog, ariaModal, menu, captured}) {
  if (modalDialog) return escape ? "native" : "close-dialog"
  if (ariaModal) return "native"
  if (menu) return "close-menu"
  if (captured) return "release"
  return "history"
}

function isModal(dialog) {
  try { return dialog.matches(":modal") } catch { return false }
}

/** Makes the remote's Back key close the open dialog or menu first, then go back a page. */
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
    const action = backAction({escape, modalDialog, ariaModal: document.querySelector('[aria-modal="true"]'), menu, captured})
    if (action === "native") return
    event.preventDefault()
    if (action === "close-dialog") modalDialog.close()
    else if (action === "close-menu") { menu.open = false; menu.querySelector("summary")?.focus() }
    else if (action === "release") active.blur()
    else window.history.back()
  }
  window.addEventListener("keydown", onKeydown)
  return () => window.removeEventListener("keydown", onKeydown)
}
