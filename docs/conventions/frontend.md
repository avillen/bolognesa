# Frontend conventions

This document defines Bolognesa's web presentation rules. It complements [Phoenix and UI](phoenix.md), [backend](backend.md), and [testing](testing.md) conventions.

## Organize by screen

Each screen owns its LiveView, template, reducers, view models, forms, and screen-specific components. Use a singular `reducer/` directory for coherent presentation operations; keep trivial assignments in the caller. Add directories only when a feature needs them.

```text
lib/bolognesa_web/live/movie/index/
  live.ex
  live.html.heex
  reducer/load.ex
  state/movie.ex
  forms/filters.ex
  components/movie_card.ex
```

Module names follow the path, such as `BolognesaWeb.Movie.Index.Reducer.Load`. This screen-based structure replaces the generic `movie_live/index.ex` layout for new screens.

## LiveViews and reducers

LiveViews handle lifecycle, params, events, messages, and async results, returning the tuples required by LiveView. Reducers coordinate presentation and call public backend facades.

Each reducer exposes `call(socket, ...)`, takes the socket first, and always returns a socket. Extra arguments carry the data needed for the operation. A reducer may call the backend, update assigns or streams, and start LiveView effects; it is not necessarily a pure function.

- Reducers contain UI coordination, not business rules or direct queries to backend schemas and private repositories.
- Backend use cases enforce rules and authorization.
- Each reducer exposes one operation through `call`. Do not dispatch several operations on an argument such as `:load` or `{:result, ...}`; give each operation its own reducer.
- The LiveView composes reducers, for example `socket |> StartScan.call(id) |> FetchScanStatuses.call()`. A reducer does not call another reducer.
- Only when a later step depends on an earlier step's outcome may a reducer call other reducers. Name it with a `Coordinator` suffix, such as `RetryImportCoordinator`.
- Steps that are not screen operations, such as cancelling a pending request, live in screen-local helper modules beside the LiveView (for example `library_rows.ex`), not in `reducer/`.
- A public reducer represents a coherent operation; do not make a module for each simple `assign`.
- Keep reducers with their screen instead of creating a global reducer module.
- When screens share the same loading steps, keep each screen's reducers and have them call a shared `BolognesaWeb.LiveSupport` helper, passing what to read (for example, `LiveSupport.Catalog` for the movie and series indexes).

## Presentation state and forms

The socket owns screen state. Do not duplicate all assigns and streams in a parallel state struct. Put screen-specific view models in `state/`; they contain only prepared display data and remain independent of domain entities and persistence schemas. Use assigns for simple state and small bounded collections; follow the [stream rules](phoenix.md#liveview-and-hooks) for growing collections. Extract shared stream helpers only after real reuse appears.

Put presentation-only models and changesets in `forms/`, using embedded schemas or schema-less changesets. They validate input shape and required fields; the backend validates business rules again. Do not expose persistence schemas to the UI. Web params arrive with string keys; convert validated form data to the atom-keyed shape promised by the backend facade.

## Loading, errors, and navigation

- Run slow work with LiveView async operations, following the [Phoenix API guidance](phoenix.md#liveview-and-hooks).
- Discard stale responses so an older request cannot replace a newer result.
- Keep loading, empty, and error states distinct. A failed refresh is not an empty collection.
- Reducers translate backend results and async failures into visible UI state and feedback.
- Put navigable filters, search, and sort in the URL and interpret them through `handle_params`.
- Hierarchical return links lead to the parent screen and preserve validated library, search, and pagination context. Keep per-tab scroll restoration bounded and normalize equivalent URLs before using them as storage keys.
- Durable work such as library scans belongs to the backend and continues when a page closes.

## Templates, components, and browser code

The screen template lives beside its LiveView. Function components receive attributes and emit events; they do not query the backend. Use LiveComponents only when their own state or lifecycle is needed. Keep components within the screen until real reuse justifies a shared location.

Extract coherent parts of a screen into function components when a named interface makes their responsibility easier to understand or change. Group closely related components in a screen-local module; use private function components for parts used only by their owning component. Do not extract solely to meet a line count or assume every component needs its own file.

Alias screen component modules in the LiveView and use the aliases in its HEEx template, for example `<MovieCard.card ... />`. Keep the component's explicit attributes and the rendered DOM contracts intact when extracting it, including stream child IDs and selectors used by hooks or browser code. Follow the [Phoenix stream and hook rules](phoenix.md#liveview-and-hooks) and verify affected interactions.

LiveView templates start with `<Layouts.app flash={@flash} current_scope={@current_scope} ...>`; authenticated screens also pass `navigation={@navigation}`, the single assign `BolognesaWeb.LibraryNavigation` keeps, and their `active_section`. Follow [Phoenix conventions](phoenix.md) for HEEx, hooks, forms, and accessible interactions.

The browser owns immediate player state such as position, volume, and fullscreen. The server owns authorization and durable business state.

Browser playback modules stay within their context. LiveView hooks adapt lifecycle and
screen events; sessions own playback use cases; views render snapshots and manage local
controls. Use named command handlers and guard clauses instead of deeply nested action
branches. Extract coherent decisions or resource lifecycles, not arbitrary line ranges.

Within Music, `player/model/` owns browser-independent rules and state transitions,
`player/operations/` coordinates use cases, `player/adapters/` wraps browser/HTTP effects,
and `player/ui/` renders snapshots and manages local controls. Keep screen action parsing
beside its hook. `bootstrap.mjs` wires the persistent host; `player/session.mjs` composes
its internal collaborators and provides the public playback facade.

| Module area | Allowed internal dependencies |
| --- | --- |
| `model/` | Other model modules only; no DOM, HTTP, clock, or browser APIs |
| `operations/` | Operations, models and the shared observed-playback helper; receive effects, cancellation, clock, and callbacks as dependencies |
| `adapters/` | Adapters and models; no session, operations, hooks, or UI |
| `ui/` | UI and models; receive snapshots and commands without importing the session or transport |
| Session/bootstrap/runtime | Compose the concrete collaborators and own their lifetime |

The browser-independent observed-playback accumulator lives in `shared/` and receives
its clock, reporting effect and qualifying rule from callers. Shared helpers do not
import Music or video modules.

`assets/test/browser_architecture_test.mjs` verifies these Music dependency boundaries
using the actual bundled import graph. A session owns one playback/lifecycle record;
operations share that record rather than introducing their own selection, retry or queue
store. Model transitions return updated display state without mutating their input.

The Music session provides one explicit command API and owns selection, queue, retries,
and source generations. Do not add speculative aliases or dynamic method fallbacks.
Audio effects and ordered asynchronous operations have separate adapters; position,
duration, and pause state come from the media element rather than duplicated mutable state.

`assets/js/browser_runtime.mjs` composes document-owned services once. Hooks borrow
`musicSession` and `mediaCoordinator` through `getBrowserRuntime()` and detach on teardown.
Media coordination exists without a Music host. Video source controllers receive explicit
browser/configuration dependencies and expose `update(config)` and `destroy()`; only outer
hooks implement LiveView lifecycle callbacks. Keep player elements mounted during source
changes to retain fullscreen and let recovery defer source attachment.

Video implementation lives under `video/player/`: source controllers in `controllers/`,
the mounted frame in `ui/`, and recovery, diagnostics and timeline beside the source
coordinator. The hook stays in `video/hooks/`. Create layers where the context has those
responsibilities; see [decision 0028](../decisions/0028-context-owned-browser-modules.md).

Use native ESM imports in browser tests and inject external dependencies such as HLS at
the controller boundary. Browser sources declare ESM in `assets/js/package.json`; this
does not change root-level Node scripts. Keep the existing build target and browser
fallbacks when introducing syntax or APIs.

## Visual design

Use the styling and accessibility rules in [Phoenix and UI](phoenix.md#heex-forms-and-accessibility). The current design uses a dark charcoal base, warm white text, and coral accents. Missing poster art must have a useful fallback.

Use the copied UI components from [decision 0031](../decisions/0031-copied-ui-components.md), which every HTML module aliases. Actions use `<Button.button>` (`default` for the primary action, `outline` for secondary ones, `play` for music playback, `subtle` for quiet secondary icon controls, `round` for icon-only controls, `shape="pill"` for fully rounded buttons of other sizes). Links that look like buttons use `button_variant/2`, and section switchers stay links with `aria-current` and the `nav` variant, which carries its own geometry, so calls add only placement. Error states use `<Alert.alert variant="destructive">`, or `MediaComponents.retry_alert` when the screen can retry, and content items use `<Card.card>`, with `tag="article"` for list items. Short status labels use `<Badge.badge>`, and form fields use `<.input>` without a `class`, which already carries the token-based look. Screen CSS keeps only placement (grid areas, responsive positions) and state hooks; buttons that browser code creates get a rule scoped to their container, such as `.music-menu-items button`. Keep actions and data tied to existing behavior; presentation changes do not imply new product capabilities.

## Interface language

Use Gettext for application-owned UI strings, with complete English and Spanish catalogs, pluralization, interpolation, and accessible labels. Do not translate backend reason codes or stored catalog data. Resolve locale at the web boundary using the signed-in account preference, browser language, then Spanish fallback. Never change process-global locale configuration per request.

Translate changeset messages when displaying them, without translating them twice. Async work should return data; prepare localized text in the presentation process or pass an explicit locale. The account language setting requires a full reload; already open tabs update when reloaded. See [decision 0016](../decisions/0016-user-locale-and-settings.md).

## Verification

Follow [testing conventions](testing.md). Cover loading, error, empty, stale-response, form, and stream behavior where relevant, without duplicating every interaction at the reducer level.
