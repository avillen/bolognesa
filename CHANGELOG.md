# Changelog

Release notes and upgrade information. See the [README](README.md) for setup and playback limits.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.8.0] - 2026-12-25

Download your media, use subtitle files, and review unidentified files faster.

### Added

- Download the original file of a movie, episode or song to your device with the new "Descargar" link, to watch or listen offline in apps such as VLC or Infuse.
- Download a whole album as one ZIP file with the new "Descargar álbum" button.
- The optional Transmission service publishes its peer port 51413 (TCP and UDP) so peers can connect; forward it on your router.
- 4K and HDR (HDR10, HLG) HEVC videos whose audio your browser cannot play now play with converted audio, if the browser supports that HEVC.
- AV1 videos whose audio your browser cannot play now play with converted audio, if the browser supports that AV1. Re-inspect files analysed before to use it.
- Turn on subtitles from `.srt` and `.vtt` files next to a video, named like it: `Movie.srt`, `Movie.es.srt` or `Movie.es.forced.srt`. The next library scan finds them.

### Changed

- Converted video is kept on disk and sent in small pieces, so conversions no longer reserve memory for the video files. `TRANSCODE_TMPFS_SIZE` is no longer used.
- Direct playback skips a briefly damaged spot in a video, losing a few seconds, instead of switching to conversion.
- While a library is analysed, the Libraries page updates its counts at most once every 2 seconds, which reduces the load on the server.
- Movie and series review work as an inbox. "Por revisar" lists only the files you can resolve (the rest are under "Otros"), an opened file searches its title on its own (series also fill in the season and episodes from the file name), results show posters, and saving moves on to the next file. Entering a TMDb ID for a movie is now a folded fallback.
- Finished background jobs are deleted after about seven days, so the job table no longer grows without limit.
- Deleting a music library is faster when it has many artists.

### Fixed

- Videos with many embedded subtitle fonts, and some MP3 files with ID3 tags, no longer fail technical analysis.
- Titles that contain a year, such as `Blade Runner 2049` or `Wonder Woman 1984`, are no longer cut at it when the release year follows.
- A TMDb outage or rate limit no longer marks files as failed after about a minute: identification keeps retrying for about an hour.
- Signing out on one device no longer stops the video that is being converted for the same account on another device.
- Episode files with a resolution or an audio codec in their name, such as `[1920x1080]` or `DDP5.1x264`, are identified instead of being left for review.
- Titles in non-Latin alphabets, such as Japanese, are no longer all treated as equal when matching TMDb results.

### Limitations

When a converted video resumes mid-file or changes audio track, subtitles can run a few seconds late ([#251](https://github.com/avillen/bolognesa/issues/251)). Video compatibility remains experimental.

## [0.7.0] - 2026-12-15

Manage your libraries, continue videos on any device, and turn on subtitles.

### Added

- Continue a movie or episode on any tab or device: opening it offers "Continue from 42:10" or "Start over". Each version keeps its own position, and watching to the end clears it.
- Turn on the subtitles embedded in a video from the Captions menu or with the `c` key. Image subtitles (such as Blu-ray PGS) are not supported.
- Administrators can rename and delete libraries. Deleting removes the library and its catalog from Bolognesa, never the files on disk, and waits until none of its files is being scanned, analysed or played.
- Every library is scanned once a day, at 03:00 UTC by default. Set `BOLOGNESA_LIBRARY_SCAN_SCHEDULE` to another cron expression, or leave it empty to turn it off.

### Changed

- Detail pages share one layout: a back link such as "← Series / Show name", the watched button next to the title, and a larger video with its actions underneath.
- The app uses the Manrope typeface on every device, with consistent text sizes, corners and shadows.
- The server stays responsive while a library is analysed: files are analysed one at a time, at the lowest priority.
- Updates without pending migrations keep the app running during the backup, so downtime drops to a few seconds.

### Fixed

- Albums stored with one subfolder per disc (such as `CD1`, `Disc 2`) show up as a single album.
- Browser tabs show the name of the current screen, and the side menu highlights the open library.
- Artists whose names have punctuation get proper initials ("AC/DC" shows "AD").
- Switching the audio no longer leaves an old subtitle line on screen, and the side menu's bottom note is no longer hidden behind the music player.

### Security

- Updated Phoenix, Phoenix LiveView and ssl_verify_fun to fix three security advisories.

## [0.6.0] - 2026-12-11

See what you have played, pick audio tracks, and enjoy a tidier music player.

### Added

- The home page now shows one shelf per library with what you played recently, laid out like the library sections, so you can pick up where you left off. A series goes straight to its next episode.
- Songs, series episodes and movies now show how many times you have played each one. Every playback you watch or listen to is kept with its date; marking as watched by hand does not count, and marking as unwatched keeps the count. Last played dates of songs recorded before this update are reset.
- In the music player and song lists, the artist and album names now open their page. On a narrow screen, tapping anywhere on the mini player opens the full player, not only the artwork.
- The music player and its queue are easier to use: the cover takes the colour of the album, the queue links each album to its page and plays a waiting song when you tap its title, and swiping down folds the full player. The "⋯" menu of each song also goes to its artist or album.
- When a video has several audio tracks, the player's settings menu lets you switch between them, for example from the dub to the original language. Playback restarts where you were. The track marked as default plays first, and the choice is not remembered when you reopen the video.

### Changed

- The play buttons on episodes, "Start"/"Continue" on a series and the recent movies shelf now open the player in full screen and start playing. Opening a title page does not. The recent movies shelf shows "Play" instead of "View details".
- Song rows show the last played date and play count with a clock and a play icon instead of a sentence, so they take less room on a narrow screen.
- A TV remote now reaches the video player's controls: Down from the video enters the control bar, Left and Right move between its buttons, and OK opens the settings menu.
- Going back from a movie page returns to the same search and page of the catalog, as series pages already did.
- When correcting a movie file, the panel shows the file name and the movie it is identified with instead of its number, also for files opened from a movie page.
- Each version on an episode page is shown as a card, like movie versions, and its correction link looks like a button.
- Dates for watched movies and episodes, last played songs, episode air dates and library scans now use the interface language, with the month written out (for example, 19 Nov 2026).
- The libraries screen reads every library's scan and analysis status in a fixed number of database queries, so it stays light while a large library is being analyzed.
- Browsers that play HEVC now get HEVC videos without video conversion: only the audio is converted when needed, so they play smoothly on a low-power server. Re-inspect Matroska HEVC files to use it.
- The server and local Compose recipes use PostgreSQL 19, with its data in a new `postgresql` volume mounted at `/var/lib/postgresql`. PostgreSQL 17 data is not migrated automatically; until it is moved, updates stop at the database configuration check.
- Deployment preflight checks the music library path (`MUSIC_PATH`) and rejects a `POSTGRES_PASSWORD` containing characters that the database URL cannot carry unencoded (`@ : / ? # [ ] %`, spaces or control characters).
- The Settings screen is now the Profile screen, at `/profile` instead of `/settings`. It shows who is signed in and the sign-out button, reachable from any screen through the menu.
- An artist's albums are listed newest release year first, with albums without a year at the end.

### Fixed

- Pressing F now leaves the full screen that a Play button opened.
- Seeking in a video whose picture is copied no longer fails with some HEVC and H.264 files with open GOPs, and no longer falls back to a full conversion.
- Going back to the music home from an album or artist page no longer keeps that page's title, artist and year in the background.
- The libraries screen no longer fails to load when a scan has lost its background job.
- When live updates are unavailable, the libraries screen now says so instead of saying the libraries failed to load.
- A library name or folder with accented characters is now checked against the same length limit the server applies, so the form flags it before you save.
- Setting up the first administrator now shows a translated message when an email address is rejected, instead of the word "invalid".
- A device pairing link with a malformed code now returns to the home page.
- Audio no longer runs ahead of the video when you resume or skip in a HEVC movie that is copied without video conversion; playback now starts at the keyframe before the chosen position.
- 1080p50 HEVC episodes and untagged 8-bit HEVC now play: HEVC up to level 4.1 is no longer limited to 30 fps, and 8-bit HEVC without color labels is treated as SDR. Re-inspect Matroska HEVC files to use it.
- "Refresh analysis" on a video that fails to play now shows that it is analyzing, says why if it is refused or fails, and retries playback by itself when the analysis finishes.
- 10-bit HEVC movies without color labels now play: they are treated as SDR and converted to 8-bit H.264 instead of asking for technical data that never appears.
- The arrow keys and TV remote move predictably: Up and Down stay in the sidebar or the page, Left returns to the current section, and Right returns to where you were.
- `restore` refuses to start while a backup, update or cleanup is running, so it never overlaps one.

### Upgrading

Includes database migrations. Before updating, keep a validated database backup and its matching application image; an older image does not undo migrations. Follow the [backup and recovery guide](deploy/compose/README.md#backup-update-and-recovery).

- **PostgreSQL 17 to 19.** The data of PostgreSQL 17 is not migrated automatically; move it before updating, following the [deployment guide](deploy/compose/README.md#backup-update-and-recovery).
- **Play history.** The migration drops the previous play counts and the last played dates of songs without a backfill, so they restart from zero. Plays from this version on are kept.

## [0.5.0] - 2026-12-09

Share Bolognesa with your household, and watch it from the TV.

### Added

- The administrator can create member accounts, reset their passwords and remove them. Members browse and play; only the administrator manages libraries and settings.
- Sign in on another device, such as a TV, by scanning a QR code from a phone that is already signed in.
- Change your own password from Settings. Passwords need at least 8 characters.
- Use Bolognesa from a smart TV with only the remote: the arrows move between posters and buttons, OK opens or plays, Back closes menus and, on TV screens, goes back, and TV screens get larger text and rows of posters.
- Several people can convert video at the same time when `TRANSCODE_MAX_SESSIONS` is raised (default 1). Each conversion uses one FFmpeg process and up to 512 MiB of temporary storage.
- Operators can add optional Transmission, Lidarr and slskd services, and schedule a nightly update to the latest verified `main` image.

### Fixed

- An album keeps playing from one track to the next in an iPhone home-screen app with the screen locked.
- Dragging the video timeline restarts conversion only once you let go.
- Video controls stay visible before playback starts, and errors in fullscreen appear above the controls.
- Stopping a conversion kills FFmpeg if it has not exited within five seconds.

### Limitations

TV remote navigation has been tested only in desktop browsers with simulated remote keys, not on physical TVs. Video compatibility remains experimental.

### Upgrading

Includes a database migration. Before updating, keep a validated database backup and its matching application image; an older image does not undo migrations. Raising `TRANSCODE_MAX_SESSIONS` also needs `TRANSCODE_TMPFS_SIZE` raised to 512 MiB per conversion.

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

[Unreleased]: https://github.com/avillen/bolognesa/compare/v0.8.0...HEAD
[0.8.0]: https://github.com/avillen/bolognesa/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/avillen/bolognesa/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/avillen/bolognesa/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/avillen/bolognesa/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/avillen/bolognesa/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/avillen/bolognesa/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/avillen/bolognesa/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/avillen/bolognesa/releases/tag/v0.1.0
