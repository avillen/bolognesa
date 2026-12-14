# 0042. Embedded subtitles

Status: Implemented locally.

## Context

Much original-language content cannot be watched without subtitles, and the player had none.
Extracting one embedded track reads the whole file, which takes minutes on the NAS for a
large Matroska file, so it cannot happen when a member presses play. Image subtitles (PGS,
VobSub, DVB) could only be shown by burning them into a transcode.

## Decision

Libraries, which owns technical inspection, owns extraction. When an inspection of a movie
or series file succeeds, the same transaction drops the subtitles of earlier revisions of the
file and enqueues one job per text track (`subrip`, `ass`/`ssa`, `mov_text`, `webvtt`) on the
`subtitle_extractions` queue at concurrency 1. A job runs `ffmpeg -map 0:<index> -f webvtt`
through the bounded command, with a 10-minute timeout and a 2 MiB output cap, and rechecks
the file afterwards like the probe. It stores the WebVTT text, or the failure after its
attempts, in `subtitle_tracks`, keyed by file, revision and stream index. A stored row makes
later jobs for that track and revision stale, so an unchanged file is never extracted again.

The text lives in PostgreSQL: a few kilobytes per track, deleted with its file. `/transcode`
is a small tmpfs that does not survive a restart.

Playback reads the rows. A video source offers extracted text tracks and lists image tracks
as unsupported; tracks not extracted yet are left out. `/movies/:id/media/:file/subtitles/:index`
and its episode twin serve a track only after the same authorization as the video file.
An HLS session plays from zero, so the player adds `offset_ms` (the session's start in the
file) to the track source and the server shifts the cues to it.

The frame renders the tracks as `data-subtitle-tracks`, and the browser keeps them as
`<track>` elements of the video. Video.js lists them in its Captions menu and captions
button and renders the cues inside its fullscreen container. A wrapper around its
`textTrack` feature keeps the `c` key and the menu from showing an unsupported track, whose
menu item is disabled. Subtitles never change negotiation or the delivery plan.

## Consequences

Subtitles of a newly added file appear some minutes after its analysis, and only after the
jobs before them in the queue. Each track reads the whole file once. A new HLS session
reloads the chosen track's cues. ASS styling and positioning are lost in WebVTT. Sidecar
`.srt`/`.vtt` files and remembering the chosen language per account are left for later
increments of #156.
