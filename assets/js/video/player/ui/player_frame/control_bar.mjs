// The skin's bottom bar of controls, inside its shadow root (decision 0035).
const bar = ".video-controls-content"
const focusable = 'button, [tabindex]:not([tabindex="-1"])'

const isBarButton = element => element.matches(`${bar} :is(${focusable})`) && !element.matches(":disabled") &&
  // Sliders and the items of menus, tooltips and the volume popover keep their own keys.
  // The slider role sits on the thumb, so match the slider elements themselves too.
  !element.closest('.media-slider, [role="slider"], .media-popup') && (element.checkVisibility?.() ?? true)

/** The bar's buttons a remote steps through with Left/Right, in reading order. */
export const barControls = skin => [...skin.shadowRoot.querySelectorAll(`${bar} :is(${focusable})`)].filter(isBarButton)

/**
 * The bar button holding keyboard focus inside the skin, or null. A clicked button keeps focus
 * too, but there the arrows keep seeking and changing the volume through the skin's hotkeys.
 */
export function focusedBarControl(skin) {
  const active = skin.shadowRoot.activeElement
  return active?.matches(":focus-visible") && isBarButton(active) ? active : null
}

/**
 * Wraps Video.js's controls feature so keyboard focus inside the skin keeps the controls shown:
 * during playback they hide after two idle seconds, taking a remote's focused button with them.
 */
export const focusedControlsFeature = native => ({
  ...native,
  attach(context) {
    const detach = native.attach(context)
    const {container} = context.target
    if (!container) return detach
    let release = null
    const sync = () => {
      // Only keyboard focus: a clicked button keeps focus, yet its controls should still hide.
      const held = Boolean(container.querySelector(":focus-visible"))
      if (held === Boolean(release)) return
      if (held) release = context.get().requestControlsLock()
      else { release(); release = null }
    }
    container.addEventListener("focusin", sync, {signal: context.signal})
    // Focus has not moved yet while focusout runs.
    container.addEventListener("focusout", () => setTimeout(sync), {signal: context.signal})
    context.signal?.addEventListener("abort", () => release?.(), {once: true})
    return detach
  },
})
