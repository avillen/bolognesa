/** Closes the open action menus under `root`, except `keep`; returns how many it closed. */
export function closeMenus(root, {keep = null, restoreFocus = false} = {}) {
  let closed = 0
  for (const menu of root.querySelectorAll?.("details[open]") || []) {
    if (menu === keep) continue
    menu.open = false
    if (restoreFocus) menu.querySelector("summary")?.focus()
    closed++
  }
  return closed
}

/** Closes the open action menus under `root` that do not contain `target`. */
export function closeMenusOutside(root, target) {
  for (const menu of root.querySelectorAll?.("details[open]") || []) {
    if (!menu.contains(target)) menu.open = false
  }
}
