# 0042. Embedded subtitles

Status: Implemented locally.

## Context

Much original-language content cannot be watched without subtitles, and the player had none.
Extracting embedded subtitles reads the whole file, which takes minutes on the NAS for a large
Matroska file, so it cannot happen when a member presses play. Image subtitles (PGS, VobSub,
DVB) could only be shown by burning them into a transcode.

## Decision

Libraries, which owns technical inspection, owns extraction. When the inspection of a movie
or series file with text subtitle tracks (SubRip, ASS/SSA, MP4 timed text, WebVTT) succeeds,
the same transaction drops the subtitles of earlier revisions and the failures of this one,
and enqueues one job for the revision on the inspection queue at the lowest priority. The job converts
every text track not stored yet to WebVTT in a single read of the file and rechecks the file
afterwards, like the probe. Each track's WebVTT, or its failure after the job's attempts, is
stored per file, revision and stream index; a stored track is not extracted again for that
revision, and only a new inspection retries a failure. Scanning and playback never wait for it.

The text lives in PostgreSQL: a few kilobytes per track, deleted with its file. The
transcoding directory holds temporary files that are removed with their session.

Playback reads the stored tracks. A video offers its extracted text tracks and lists image
tracks as unsupported; tracks not extracted yet are left out. Each track is served as WebVTT
under the video's own movie or episode route, after the same authorization as the video.
An HLS session plays from zero, so the player asks for the cues shifted to the session's
start in the file.

The player adds the tracks to the video, so the Video.js Captions menu, the captions button
and the `c` key work with them in direct playback and HLS, also in fullscreen and with the
remote. Unsupported tracks cannot be chosen. Subtitles never change the delivery plan.

## Consequences

Subtitles of a newly added file appear some minutes after its analysis, once no inspection or
earlier extraction is waiting. One media tool reads the disk at a time, so an inspection that
arrives during an extraction waits for it to finish. If ffmpeg cannot convert one track, the
whole revision's extraction fails until the next inspection. A new HLS session reloads the
chosen track's cues. ASS styling and positioning are lost in WebVTT.
