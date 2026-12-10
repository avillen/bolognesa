# 0038. Per-play history

Status: Implemented locally. Supersedes [0036](0036-per-account-play-counts.md).

## Context

[0036](0036-per-account-play-counts.md) stored one `play_count` per account and item with
no history behind it, so the date of each playback was lost and unmarking discarded the
count. Accounts now want every observed playback kept, with the count derived from it.

## Decision

Each context owns one append-only table of observed plays: `music_plays` (account, track),
`movie_plays` (account, movie) and `series_plays` (account, episode, optional part, with the
part rule of `series_watched_entries`). Each row holds `played_at` and nothing else.
Deleting an account or item deletes its plays. There is no `play_count` column and no
`music_listening_activity` table: the count is the number of plays and a track's last
played date is the latest play.

Only observed playbacks append plays, under the qualifying rules of 0029 and the
listening rules; recording updates the watched row and appends the plays in one
transaction, one per entry for a whole-file series version. Marking by hand never appends
a play. Unmarking deletes the watched row and keeps the plays, so the pages show the count
next to the watched information, or alone when unwatched, and nothing when it is 0.

## Consequences

Reads aggregate an account's plays in the same query that loads the rows, joining a
subquery filtered by account and grouped per item; an index leading with account and item
keeps it an index-only scan, and another leading with the item serves deletions. The
migration does not backfill: earlier counts and music activity dates are discarded.
Rollback restores the previous tables and columns empty, and refuses to run while any play
exists. History UI, statistics, retention and partitioning remain out of scope.
