# 0042. Embedded subtitles

Status: Implemented locally.

## Context

Much original-language content cannot be watched without subtitles, and the player had none.
Extracting one embedded track reads the whole file, which takes minutes on the NAS for a
large Matroska file, so it cannot happen when a member presses play. Image subtitles (PGS,
VobSub, DVB) could only be shown by burning them into a transcode.

## Decision

Libraries, which owns technical inspection, owns extraction. When an inspection of a movie
or series file with text tracks (`subrip`, `ass`/`ssa`, `mov_text`, `webvtt`) succeeds, the
same transaction drops the subtitles of earlier revisions and the stored failures of this one,
and enqueues one job for the revision on the `subtitle_extractions` queue at concurrency 1.
The job converts every text track without a stored row in a single ffmpeg read of the file,
one `-map 0:<index> -f webvtt` output per track in a private temporary directory, through
the bounded command with a 10-minute timeout; it rechecks the file afterwards like the probe.
Each track's WebVTT (at most 2 MiB), or its failure after the job's attempts, is stored in
`subtitle_tracks`, keyed by file, revision and stream index. A stored track is not extracted
again for that revision; only a new inspection retries its failure.

The inspection reconciliation also enqueues, at most 100 files a run, the revisions whose text
tracks have nothing stored and that never had an extraction job, so files inspected before
extraction existed, or whose job was lost, get their subtitles without a manual step.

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
jobs before them in the queue. Each extraction reads the whole file once; one track that ffmpeg
cannot convert fails the whole pass for that revision. A new HLS session
reloads the chosen track's cues. ASS styling and positioning are lost in WebVTT. Sidecar
`.srt`/`.vtt` files and remembering the chosen language per account are left for later
increments of #156.
