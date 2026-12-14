# 0040. Library deletion

Status: Implemented locally.

## Context

Administrators need to remove a library they no longer want. A library owns scans, media
files and their inspections, identifications and music imports. Movies and series are
global, unique by TMDb id, so one can be linked to files in several libraries; music is
library-local ([0018](0018-local-music-catalog.md)). The schema has no `on_delete` from
`library_scans` and `media_files` to `libraries`, and music uses `restrict`.

## Decision

Deletion is a hard delete in one transaction, behind the admin check, that locks the
library row first. A scan request inserts a row referencing the library, so it waits for
the lock and then fails, and a request committed earlier is seen by the checks. Deletion is
refused, naming the work, while a scan, inspection, identification or music import is
pending or running, or a transcode session is open on one of its files; nothing is
cancelled. Direct playback opens no server session: each byte range request opens and
closes the file.

Libraries orchestrates and each context deletes its own rows through a
`delete_library_in_transaction!/2` facade call that rolls the transaction back while its
own work is active. Movies and Series delete the identifications of the library's files,
then the movies and series no remaining identification links, with their seasons and
episodes; watched rows and plays go through their existing `on_delete: :delete_all`. A
shared movie or series stays whole. Music deletes the library's imports, tracks, albums and
artists, and plays go with tracks. Libraries then deletes files, whose inspections cascade,
scans and the library. Original files are never touched and nothing is recoverable.

## Consequences

Deletion uses explicit ordered deletes instead of new cascades, so no migration can let a
library take shared movies or series with it. Transcode sessions live in memory and no
database lock covers them: a session opened between the check and the commit keeps playing
its already open file until it ends. The `catalog_entries` table named in the issue no
longer exists since the content contexts were split.
