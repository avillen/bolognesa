# 0035. TV remote navigation

Status: Implemented locally.

## Context

A smart TV browser, such as Hisense VIDAA, has only a remote: arrow keys, OK (Enter) and
Back. Bolognesa assumed a mouse, touch or a keyboard with Tab, and its listings were
grids sized for a desk. The QR sign-in in [0034](0034-qr-code-device-pairing.md) already
covers signing a TV in.

## Decision

Remote navigation is always on, for every browser. There is no device detection and no
setting. `shared/spatial_navigation.mjs` moves focus with the arrow keys between two zones
marked `data-nav-zone`: the sidebar navigation and the page content in `<main>`. OK
activates the focused link or button natively. Candidates are visible, enabled links,
buttons, fields, summaries and tabbable elements, outside closed `<details>` and `[inert]`.

In the sidebar, Up and Down step through its items and stop at both ends; Right enters the
content. In the content, an arrow focuses the candidate strictly in that direction,
preferring those in the same row or column, then the nearest, then the best aligned.
Off-screen candidates count, and focusing scrolls them into view; poster links add
`scroll-margin-block` to keep part of the neighbouring row in view. When nothing lies that
way, Left enters the sidebar and Up or Down scroll the page; Up and Down never cross zones.
Entering a zone focuses its last focused element, the sidebar's current page, the
sidebar link for the page's first path segment (`/movies/1` enters on the movies link), or
the first content candidate on screen. With nothing focused, or focus outside both zones such
as on the brand link, the arrows start in the content. An open modal `<dialog>`, such as
the mobile navigation, or an open `<details>` menu holding focus, keeps the arrows inside it.

`shared/remote_navigation.mjs` handles Back: `Backspace`, `Escape`, `BrowserBack`,
`GoBack` and key codes 461 (webOS) and 10009 (Tizen), never while typing in a field.
A non-Escape Back key is redispatched as `Escape`, so the existing Escape bindings of
the music menus, the expanded music player and the library dialogs close them first.
Otherwise it leaves fullscreen, closes the open modal `<dialog>` or the `<details>` menu
holding focus, or releases focus from the video player; on a control bar button the page
hotkeys take it first and return focus to the frame. Only on TV screens, when
`matchMedia` matches the same query as the `tv` variant below, does it then call
`history.back()`; elsewhere Escape and Backspace keep their usual behaviour. Textareas
keep every arrow. Single-line fields keep Left/Right only to move the caret, until it
reaches the start or the end with nothing selected; Up/Down always leave them. Sliders
keep Left/Right. Selects navigate like buttons and open with OK.

The video frame is focusable, marked `data-captures-arrows`, and takes focus when the
page opens with nothing focused. While the frame itself is focused, OK (Enter) plays or
pauses (after a playback error it focuses the first error action), Left/Right seek, Up
moves focus to the nearest element above it, since remotes have their own volume keys,
and Down enters the skin's control bar on its first button. On a bar button reached with
the keys (a clicked one keeps the skin's seek and volume arrows), Left/Right
step to the previous or next button, Up returns to the frame, Down leaves the player
downward and OK clicks natively; keyboard focus there keeps the controls from hiding. An
open Video.js menu, a slider, or fullscreen keeps every arrow for Video.js, whose menus
already move with Up/Down, open submenus with Right and close with Escape. Elsewhere the
page hotkeys stop the arrow event before Video.js and move focus with the same search,
which leaves out the frame and everything inside it when leaving the player.

The TV layout uses a Tailwind `tv` custom variant,
`@media (hover: none) and (min-width: 1280px)`: TV browsers driven by a remote report no
hover, and the width keeps phones and portrait tablets out. The variant also matches a
viewport of exactly 1280x720, the size of Full HD TVs drawn at 1.5x that report a pointer,
such as the VIDAA browser; there it sets only the layout, and Back with Escape or
Backspace stays limited to `(hover: none)`. A desktop window of exactly 1280x720 gets the
TV layout too. Under it the base text is
25% larger, the shell keeps 5% overscan margins and the focus ring is thicker. The movie,
series and music listings keep their grids on every device, so focus moves through the
grid and scrolls the focused poster into view vertically. With a pointer-style remote or a
mouse, a row without a scrollbar could not be scrolled comfortably, so the rows were dropped.

## Consequences

When Up or Down finds nothing else to focus in the page content, the page scrolls by
most of a screen, so text beyond the last link or button stays reachable. On TV
screens Escape or Backspace with nothing open goes back a page. Large touch tablets in
landscape match the `tv` variant and get the TV layout; TVs whose remote acts as a
pointer report hover and keep the desktop layout, though arrow navigation still works.
With focus outside the video player, the arrows no longer seek, and Up/Down on the
focused frame no longer change the volume. Spatial navigation does not enter Video.js's
shadow root; the page hotkeys step through its control bar instead, so a remote reaches
every control and the settings menu, including the audio track
([0037](0037-audio-track-selection.md)). Behaviour on physical TVs has not been verified by
automated tests.
