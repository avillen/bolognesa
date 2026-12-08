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
holding focus, releases focus from the video player, and only then calls
`history.back()`.

The video player owns the arrows (seek and volume) only while focus is in its frame or
it is fullscreen. The frame is focusable, marked `data-captures-arrows`, and takes focus
when the page opens with nothing focused, so a fresh watch page still seeks with the
arrows. Elsewhere the page hotkeys stop the arrow event before Video.js and call the
polyfill's `navigate()`.

The TV layout uses a Tailwind `tv` custom variant,
`@media (hover: none) and (min-width: 1280px)`: TV browsers driven by a remote report no
hover, and the width keeps phones and portrait tablets out. Under it the base text is
25% larger, the shell keeps 5% overscan margins, the focus ring is thicker, and the
movie, series and music listings become horizontal rows that scroll the focused poster
into view. Other screens keep their layout.

## Consequences

Escape or Backspace with nothing open now goes back a page in every browser. Large
touch tablets in landscape match the `tv` variant and get the TV layout; TVs whose
remote acts as a pointer report hover and keep the desktop layout, though arrow
navigation still works. With focus outside the video player, the arrows no longer seek;
clicking the player or returning to it restores them. Behaviour on physical TVs has
not been verified by automated tests.
