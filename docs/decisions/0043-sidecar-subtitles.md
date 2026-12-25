# 0043. Sidecar subtitles

Status: Implemented locally.

## Context

Many videos come with their subtitles in a `.srt` or `.vtt` file next to them, which
[embedded extraction](0042-embedded-subtitles.md) does not see. These files are added, replaced
and removed at any time, while the video stays the same.

## Decision

The scan matches sidecars to videos by name within a folder and reads only their size and date.
Each video carries its sidecars in the scan batch, and the transaction that saves the batch makes
the stored set match: rows of removed files go, new files get a row, and a changed file gets a new
row in place of the old one, so a row's ID identifies one version of the file. The video's revision
does not take part, so a sidecar never causes a new inspection or identification.

The same transaction enqueues the pending conversions, which run through the use case, job limits
and queue of embedded extraction, with their own storage and extractor. A sidecar is read
within the 2 MiB track limit, normalized to UTF-8 in a private copy and converted by ffmpeg with
the input format forced, so its content cannot make ffmpeg open other files. The text or the
failure is stored in the row. An unreadable or invalid file is not tried again until it changes; a
timeout, a missing tool or an inaccessible source is retried by the next scan.

Playback offers converted sidecars after the embedded tracks, also for a video without embedded
tracks or inspection, as `sidecar-<id>` under the video's own subtitle route. A sidecar is
served only when it is one of the tracks offered for that video.

## Consequences

A sidecar appears after the next scan, once its conversion has run. While a changed file is
converted, its track is not offered. Bytes that are not valid UTF-8 are read as Windows-1252, so
text in another legacy encoding shows wrong characters. Two videos with the same name and
different extensions share their sidecars, each with its own converted copy.
