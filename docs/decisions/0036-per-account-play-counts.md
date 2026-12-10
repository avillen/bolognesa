# 0036. Per-account play counts

Status: Superseded by [0038](0038-per-play-history.md).

## Context

[0029](0029-series-watched-entries.md) kept watched state "without viewing history or
consumption analytics", with no count. Accounts now want to see how many times they
played each song, series entry and movie, without any history behind the number.

## Decision

Each row already owned by an account and one item (`music_listening_activity`,
`movies_watched`, `series_watched_entries`) gains a non-negative `play_count`. There
is one count per account and item, never an aggregate per series, album or artist.

Only observed playbacks count. Recording a playback inserts the row with 1 or adds 1
in the same atomic upsert that retains the greatest timestamp; a whole-file series
version adds 1 to every entry it marks, following the rules of 0029. The existing
per-attempt deduplication already yields one report per attempt, so nothing new
deduplicates. Qualifying rules are unchanged.

Marking as watched by hand never changes a count: a new row is created with 0 and an
existing row only updates its timestamp. Unmarking deletes the row and the count with
it, so the next observed playback starts again at 1. The pages show the count next to
the watched or last-played information and nothing when it is 0.

## Consequences

Counts are a best-effort total, not a history: there are no events, per-play dates,
statistics or rankings. The migration backfills music rows with 1, which were always
observed, and movie and series rows with 0, because manual marks cannot be told apart
from observed playbacks. Rollback drops the column, and refuses to run while any count exceeds its backfill value (0 for movies and series, 1 for music). The Series and
Movies repository ports separate `mark` (manual) from `record` (observed) so only
`record` counts.
