export function isEditable(element) {
  return Boolean(element?.closest?.("input, textarea, select, [contenteditable]"))
}

export function isModal(dialog) {
  try { return dialog.matches(":modal") } catch { return false }
}

/** The page scroll that stands in for a focus move when Up or Down has nothing left to focus. */
export function scrollPage(window, dir) {
  if (dir !== "up" && dir !== "down") return
  const behavior = window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"
  window.scrollBy({top: (dir === "up" ? -0.8 : 0.8) * window.innerHeight, behavior})
}
