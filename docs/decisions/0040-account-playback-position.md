# 0040. Account playback position

Status: Implemented locally. Supersedes the checkpoint half of [0024](0024-tab-playback-recovery.md);
its diagnostics half stays.

## Context

[0024](0024-tab-playback-recovery.md) kept the video position in a `sessionStorage`
checkpoint, so it only survived a reload in the same tab for up to 12 hours. Members want to
stop a movie or episode on one device and continue it on another.

## Decision

Playback, the context that owns playback of media files, owns one saved position per
account and physical file in `playback_positions`: the whole-file position in milliseconds
and `updated_at`, upserted in a single row. Each version keeps its own position; choosing
another version starts it from zero. Deleting the account or the file deletes the row.

The browser saves from the listeners `playback_recovery.mjs` already has: at most every 15
seconds while playing, and at once on pause, seek, page hide and hook teardown. It never
sends positions under 30 seconds, and the server ignores them too. A save is accepted only
for the current ready attempt and its file, only before that attempt counts as watched,
and only if the account can play that file as that movie or episode. Failed saves never
interrupt playback.

When playback qualifies as watched ([0029](0029-series-watched-entries.md),
[0032](0032-movies-watched-state.md)), Movies and Series clear the position of the played
file in the same transaction that records it, through Playback's transaction-aware facade,
so the next play starts at the beginning.

Opening a movie, episode or part with a saved position shows *Continue from mm:ss* and
*Start over* before the attempt starts; *Continue* takes focus for the TV remote
([0035](0035-tv-remote-navigation.md)). Continuing gives the attempt that start, which
outranks the browser's hint and is dropped at or past the file's end. HLS is prepared once
at that offset, as 0024's `initial: {position_ms, paused}` hint was; direct play seeks after
metadata loads. The same-tab checkpoint is removed: a same-file retry sends the last
observed position from memory as that hint.

## Consequences

A reload or crash can lose up to 15 seconds and asks instead of resuming silently, and it
no longer keeps the pause state. A playback live in two places saves from both, and the
last save wins. A *Continue watching* shelf and music are out of scope.
