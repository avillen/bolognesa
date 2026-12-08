# Changelog

Release notes and upgrade information. See the [README](README.md) for setup and playback limits.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Use Bolognesa from a smart TV with only the remote: the arrows move between posters and buttons, OK opens or plays, Back closes menus and, on TV screens, goes back, and TV screens get larger text and rows of posters.
- Several people can convert video at the same time when `TRANSCODE_MAX_SESSIONS` is raised (default 1). Each conversion uses one FFmpeg process and up to 512 MiB of temporary storage.

### Fixed

- Arrow and remote navigation moves one row of posters per press instead of creeping down the page, and stays in the page content instead of jumping to the sidebar.
- Stopping a conversion kills FFmpeg if it has not exited within five seconds.

## [0.4.0] - 2026-11-29

Movies now remember what you have watched.

### Added

- See which movies you have watched, and mark a movie as watched or unwatched from its page.
- Spot watched movies in the Movies catalog at a glance.
- Return to recently watched movies from a shelf at the top of the Movies library.

### Changed

- Lay out the Movies library like the Series library.
- Load music, movie and series catalogs faster, especially on large libraries.

### Fixed

- Reloading a video in the same tab resumes at the saved position and keeps it paused if it was paused.
- Movie and series grids fill every row.

### Limitations

The position within a movie or episode is still not saved across tabs or devices. Video compatibility remains experimental.

### Upgrading

Includes a database migration. Before updating, keep a validated database backup and its matching application image; an older image does not undo migrations.

## [0.3.0] - 2026-11-22

Series now remember what you have watched.

### Added

- See which episodes you have watched, and mark episodes or whole seasons as watched or unwatched.
- Continue a series from the next episode, or replay it once finished, from its page or from the top of the Series library.
- Control the video player with keyboard shortcuts from anywhere on the page: `n` plays the next episode, `p` restarts or goes back.

### Changed

- Redesign the music library and player, with a floating mini player on phones.
- Show player status and errors inside the video.
- Play more videos without conversion, convert more old formats, and keep motion smooth on 50/60 fps sources.

### Fixed

- Video no longer reloads on iPhone after about seven minutes.

### Limitations

The position within an episode is still not saved across tabs or devices. Movies have no watched state. Video compatibility remains experimental.

### Upgrading

Includes a database migration. Before updating, keep a validated database backup and its matching application image; an older image does not undo migrations. Existing video files may need a fresh inspection to benefit from the playback changes; see the [playback guide](docs/playback.md).

## [0.2.0] - 2026-11-08

Better music listening.

### Added

- Keep music playing while browsing, with a persistent player and an editable queue.
- Revisit recently played albums, continue from the last heard track, or replay from the beginning.
- Track listening dates and use system media controls where supported.
- Search as you type.

### Changed

- Improve video compatibility, avoid unnecessary conversion, and preserve the player across episode changes.
- Simplify library management.

### Limitations

Music playback and queues last only within the current tab and do not survive a full reload. System controls depend on browser support.

Video compatibility remains experimental. Conversion supports one shared session, without HDR tone mapping. Video progress is not saved to accounts or shared across devices. Physical iPhone, Bluetooth, and ARM64 NAS playback need further testing.

### Upgrading

Includes database migrations for listening activity. Before updating, keep a validated database backup, its matching application image, and private configuration. Compatibility between 0.x releases is not guaranteed; an older image does not undo migrations. Existing video files may need a fresh inspection for compatibility selection; see the [playback guide](docs/playback.md).

## [0.1.0] - 2026-10-29

First experimental preview for private home use.

### Added

- One administrator account and movie, series, and music libraries.
- Recoverable scanning and inspection, TMDb identification, and manual corrections.
- Movie/episode playback, file versions, episode continuation, and numbered episode parts.
- Limited FFmpeg/HLS video conversion and best-effort same-tab position/pause recovery.
- Local tracks, artists, albums, and ordered album playback.
- Local Docker setup and a private Linux server profile with backup/restore tools.
- Public Linux AMD64/ARM64 images at `ghcr.io/avillen/bolognesa:v0.1.0`, with the immutable digest recorded in the release notes, and a source-build alternative from tag `v0.1.0`.

### Limitations

Playback depends on the browser, container, codecs, and hardware. Video recovery is temporary and does not provide saved account progress or cross-device resume. Music stops when leaving its screen or reloading. The LAN/HTTP deployment must not be exposed directly to the public Internet.

### Upgrading

Database compatibility is not guaranteed during 0.x development. Before updating, keep a validated backup and its matching application image. Follow the [backup and recovery guide](deploy/compose/README.md#backup-update-and-recovery).

[Unreleased]: https://github.com/avillen/bolognesa/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/avillen/bolognesa/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/avillen/bolognesa/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/avillen/bolognesa/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/avillen/bolognesa/releases/tag/v0.1.0
