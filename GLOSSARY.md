# Glossary

Domain terms with a precise meaning in Bolognesa. Use them as defined in code, issues, and documentation.

## Catalog

**Catalog**: the movies, series, seasons and episodes Bolognesa keeps because at least one file is identified with them. Anything no file is identified with any more is dropped.

**Provider metadata**: what an external provider reports about a movie, series, season or episode, known only by the provider's identifier and not yet part of the catalog. A season's provider metadata lists all its episodes, including those no file matches. _Avoid_: details.

## Playback

**Playback attempt**: one browser's try at playing a video file, from version selection until it is ready, fails, or ends. It owns the probe, delivery plan, temporary transcode session, and a single recovery to a compatible plan. Events that do not belong to the current attempt are ignored. _Avoid_: playback session (that is the server-side transcode session), playback state.

## Movies

**Watched movie**: an account's recorded latest watched date and play count for one catalog movie, whichever version was played. The count includes only observed playbacks, not manual marks. It records no viewing history and does not prove that every moment was played. _Avoid_: watched version, watched file.

## Series

**Episode**: a provider catalog episode of a season, identified by its season and number. _Avoid_: entry (when you mean the catalog episode).

**Part**: one explicitly numbered physical piece of a single episode, from 1 to 100. _Avoid_: segment, chapter.

**Entry**: one item in a season list: a provider episode, or one numbered part of it when the episode is split across files. Known unavailable entries are still entries. Several physical sources can represent the same entry. _Avoid_: season entry, episode target, episode card, file, version.

**Version**: a file that plays an entry. A whole-episode file of a split episode is a version, not an extra entry. _Avoid_: copy, file (when you mean its role in the catalog).

**Watched entry**: an account's recorded latest watched date and play count for one entry, identified by catalog episode and optional part number. The count includes only observed playbacks, not manual marks. It records no viewing history and does not prove that every moment was played.

**Adjacent entry**: the entry just before or after another in the same season, whether or not it is available. _Avoid_: episode target, neighbor episode.

**Next entry**: the entry automatic continuation opens after a played entry ends: its next part, or the first entry of the next available episode across seasons. _Avoid_: next episode, auto-advance target.

**Continue target**: the entry a series page offers to open for an account. Start at the first regular entry when nothing is watched; otherwise the entry after the most recently watched one (ties go to the furthest in season and part order), even if it is unavailable. Specials (season 0) are not part of the order. _Avoid_: resume position, next episode.

**Replay**: the Continue target when no available entry follows the most recently watched one: it restarts at the first regular entry.

## Music

**Track**: one audio file of a music library with a stable local identity. It keeps that identity when its tags are refreshed; a copy or a rename at another path is a different track. See [decision 0018](docs/decisions/0018-local-music-catalog.md). _Avoid_: song (in code and contracts), file (when you mean its role in the catalog).

**Listening activity**: an account's latest listening date and play count for one track. The browser reports it after 30 seconds of observed playback, or half of a shorter track; pauses and seeks do not count. It survives refreshes and replacements at the same path, and it neither records a listening history nor proves that a track or album was finished.

**Recent album**: one of the up to three distinct available albums an account heard most recently in the selected library, with the track it should continue from. Albums without an available file are never recent.

**Continue**: the Recent album action that resumes at the latest heard track within the album's queue. When that track is the album's last available one, Continue gives way to **Replay**, which starts the album again from its first track.

**Queue**: the ordered tracks the persistent player plays in one browser tab, with at most 500 tracks per album. The server authorizes each track; the queue is not kept across tabs, devices or document reloads. See [decision 0027](docs/decisions/0027-persistent-music-player.md).
