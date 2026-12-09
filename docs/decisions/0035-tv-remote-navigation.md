# 0035. TV remote navigation

Status: Implemented locally.

## Context

A smart TV browser, such as Hisense VIDAA, has only a remote: arrow keys, OK (Enter) and
Back. Bolognesa assumed a mouse, touch or a keyboard with Tab, and its listings were
grids sized for a desk. The QR sign-in in [0034](0034-qr-code-device-pairing.md) already
covers signing a TV in.

## Decision

Remote navigation is always on, for every browser. There is no device detection and no
setting. `assets/js/app.js` loads the WICG
[spatial navigation polyfill](https://github.com/WICG/spatial-navigation) (MIT), vendored
as `assets/vendor/spatial-navigation-polyfill.js` with its licence beside it: arrow keys
move focus to the nearest link, button or field in that direction, and OK activates it
natively. Interactive elements are links and buttons, so every one is reachable.

`shared/remote_navigation.mjs` handles Back: `Backspace`, `Escape`, `BrowserBack`,
`GoBack` and key codes 461 (webOS) and 10009 (Tizen), never while typing in a field.
A non-Escape Back key is redispatched as `Escape`, so the existing Escape bindings of
the music menus, the expanded music player and the library dialogs close them first.
Otherwise it leaves fullscreen, closes the open modal `<dialog>` or the `<details>` menu
holding focus, or releases focus from the video player. Only on TV screens, when
`matchMedia` matches the same query as the `tv` variant below, does it then call
`history.back()`; elsewhere Escape and Backspace keep their usual behaviour. Arrows keep
their native meaning on sliders (Left/Right) and selects (Up/Down); the other axis
still leaves them.

The polyfill's default action only considers visible candidates and otherwise scrolls
40px, so a row below the fold took many presses. `<html>`, `<main>` and the poster grids
set `--spatial-navigation-action: focus`: every candidate counts and focusing scrolls it
into view. `<main>` is also a spatial navigation container, so arrows stay in the page
content while it has a target in that direction, before reaching the sidebar or player.
The polyfill reads both properties only from inline `style` attributes, not stylesheets.
Poster links add `scroll-margin-block` to keep part of the neighbouring row in view.

The video frame is focusable, marked `data-captures-arrows`, and takes focus when the
page opens with nothing focused. While the frame itself is focused, OK (Enter) plays or
pauses (after a playback error it focuses the first error action), Left/Right seek, and
Up/Down move focus to the nearest element outside it, since remotes have their own
volume keys. A control inside the player, or fullscreen, keeps every arrow for Video.js.
Elsewhere the page hotkeys stop the arrow event before Video.js and call the polyfill's
`navigate()`.

The TV layout uses a Tailwind `tv` custom variant,
`@media (hover: none) and (min-width: 1280px)`: TV browsers driven by a remote report no
hover, and the width keeps phones and portrait tablets out. Under it the base text is
25% larger, the shell keeps 5% overscan margins, the focus ring is thicker, and the
movie, series and music listings become horizontal rows that scroll the focused poster
into view. Other screens keep their layout.

## Consequences

When Up or Down finds nothing else to focus anywhere in the document, the page scrolls
by most of a screen, so text beyond the last link or button stays reachable. On TV
screens Escape or Backspace with nothing open goes back a page. Large touch tablets in
landscape match the `tv` variant and get the TV layout; TVs whose remote acts as a
pointer report hover and keep the desktop layout, though arrow navigation still works.
With focus outside the video player, the arrows no longer seek, and Up/Down on the
focused frame no longer change the volume. The player's own menus, such as subtitles,
live in Video.js's shadow root, which spatial navigation does not enter; a remote gets
play, pause and seeking only. Behaviour on physical TVs has not been verified by
automated tests.
