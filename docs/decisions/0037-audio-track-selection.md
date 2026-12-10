# 0037. Audio track selection

Status: Implemented locally.

## Context

Files often carry several audio tracks, such as a dub and the original language.
Negotiation mapped the first audio stream by index, so members could not choose.

## Decision

A delivery plan carries one audio track. Candidates are built for the requested track,
otherwise the default-flagged one, otherwise the first by index. Plan selection and
validation rebuild candidates for the plan's own track, so a non-default choice stays
consistent with the source checks.

When a file has two or more audio tracks, the Audio submenu of the Video.js settings
menu lists them: the frame renders them as `data-audio-tracks`, and a wrapper around
Video.js's `audioTrack` feature publishes them in place of the native track list.
Choosing another track starts a new attempt for that track at the browser's current
position and play state: the session stops, candidates load and are probed again,
because the track's codec decides which deliveries exist. A remote reaches the menu
through the control bar ([0035](0035-tv-remote-navigation.md)). HLS never offers
alternative audio renditions (`EXT-X-MEDIA`): one producer per session keeps memory
within what the server has.

## Consequences

Switching restarts the conversion, with a short wait. Retrying or re-analysing the same
file keeps the chosen track; another version or reopening the video uses the default again.
Direct file playback, where the browser picks the track, offers no menu. Labels come
from the track language, codec and channels; track titles are not inspected.
