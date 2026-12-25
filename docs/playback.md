# Video compatibility

Bolognesa checks the browser's reported support for each selected file before loading media. A format being eligible below does not guarantee playback on every device. Container, exact codec/profile/level, pixel format, resolution, audio and the browser's available playback APIs all matter.

## Delivery and format limits

| Delivery | Eligible input and behavior |
| --- | --- |
| Original file | MP4/MOV or Matroska/WebM with exact recognized H.264/HEVC/AV1 and optional AAC-LC identifiers, unambiguous tracks, and a positive browser test. Matroska is not automatically playable on iPhone. Other originals can be tried explicitly without a compatibility promise. |
| HLS remux | Copy H.264 Constrained Baseline, Main or High, level 4.1 or lower, 8-bit yuv420p, up to 1920×1080 at 30 fps. HEVC and AV1 are copied as described below. Audio is absent, AAC-LC, implicitly signalled HE-AAC or MP3, mono/stereo at 32, 44.1 or 48 kHz, when the browser confirms the copied codec. |
| HLS audio conversion | Preserve eligible H.264, HEVC or AV1 (see below) video and convert selected audio to AAC-LC stereo, 48 kHz, 128 kbps. This handles audio that cannot be copied, such as AC-3, E-AC-3, DTS or HE-AACv2, and copied audio the browser rejects. |
| HLS video/full conversion | Used only when video cannot be copied (copied HEVC or AV1 is preferred when the browser supports it). Requires known SDR source facts, or untagged 8-bit yuv420p H.264, untagged HEVC Main (8-bit) or Main 10 and legacy codecs such as Xvid/DivX. Encode H.264 Constrained Baseline level 4.1, 8-bit yuv420p, up to 1920×1080 and 30 fps (higher rates are halved or divided evenly), with an 8 Mbps video maximum; copy eligible AAC or convert audio as needed. |
| HEVC | Original delivery needs a positive exact browser test. Main and Main 10 SDR video, and Main 10 HDR10 or HLG video that declares `smpte2084` or `arib-std-b67` transfer, `bt2020` primaries and `bt2020nc` matrix, up to 3840×2160 and level 5.1 (any frame rate that level allows, such as 2160p60) can be copied into HLS with fMP4 segments (`hvc1`) while audio is copied as AAC or converted to AAC-LC, when the browser positively supports that HEVC. Otherwise known-SDR and untagged Main or Main 10 sources are encoded to H.264 under the video-conversion limits above. Matroska files inspected before HEVC copy was available need a new inspection. |
| AV1 | Original delivery needs a positive exact browser test. Main profile 8-bit (yuv420p) and 10-bit (yuv420p10le) SDR video, and 10-bit HDR10 or HLG video with the same color declarations as HEVC, up to 3840×2160 and level 5.1 can be copied into HLS with fMP4 segments (`av01`), under the same audio and browser-support rules as HEVC. AV1 with known SDR color facts can also be encoded to H.264 under the video-conversion limits above; untagged or HDR AV1 cannot. Files with AV1 video inspected before AV1 copy was available need a new inspection. |
| HDR | Fully declared HDR10 and HLG HEVC Main 10 and 10-bit AV1 can be copied as described above. No HDR conversion or tone mapping. Dolby Vision is not detected: a file with an HDR10-compatible base layer is copied as HDR10. |

Copied video with a known average bitrate above 8 Mbps is excluded. Missing average bitrates remain unknown. Video copying may preserve absent color declarations; explicitly unsupported color declarations exclude it, including HDR ones other than the complete HEVC or AV1 HDR10 or HLG set above. Video encoding requires known SDR color facts, or 8-bit yuv420p video in H.264 (with a known profile) or a legacy codec such as MPEG-4 Part 2 (Xvid/DivX), MS-MPEG-4, MPEG-1/2, H.263, FLV1, WMV or VC-1, or HEVC Main (yuv420p, 8-bit) or Main 10 (yuv420p10le, 10-bit); HDR10 and HLG declare their transfer, so absent declarations on those sources are treated as SDR (an unlabelled HDR source would look washed out). Present declarations must still be SDR-safe. HLS uses the first non-cover video stream.

Embedded text subtitles (SubRip, ASS/SSA, MP4 timed text and WebVTT) are converted to WebVTT in the background after a file's inspection, once no other inspection is waiting, all of a file's tracks in one read, and again only when the file changes or is analysed again after a failure. Once converted, a track appears in the player's Captions menu and the `c` key turns subtitles on and off, in direct playback and HLS, also in fullscreen. Choosing a subtitle never changes the delivery.

Subtitles can also come from `.srt` and `.vtt` files next to the video, which work the same way in the player and are listed after the embedded tracks. They are named after it: `<video>.srt`, `<video>.<language>.srt` or `<video>.<language>.forced.srt` (or `.vtt`), where `<video>` is its file name without the extension and `<language>` a code such as `es`, `spa` or `pt-BR`. Other names are ignored, and a name that fits two videos goes to the one with the longer name. A library scan picks up new, changed and removed files without analysing the video again, and new and changed ones are converted in the background afterwards. A file without valid subtitles is not tried again until it changes; after a temporary failure, such as a timeout, the next scan tries again. The files can be UTF-8, UTF-16 with a byte order mark or Windows-1252, up to 2 MiB.

Image subtitles (PGS, VobSub, DVB) are listed as unsupported and cannot be chosen; there is no burn-in. Subtitles start off. ASS styling and positioning are not kept.

The least expensive positively supported delivery wins, skipping deliveries the browser predicts will stutter when a smoother one is supported. HLS.js requires exact MediaSource codec support; native HLS requires a recognized playlist type and positive exact stream-codec support. For a generic playlist MIME, WebKit's `maybe` recognizes the transport; exact stream codecs must still return `probably`. Uncertain codec support does not silently become supported.

One shared conversion/remux session is available. Preparation, storage, authorization and cleanup limits still apply. Browser predictions do not prove actual decoding or network throughput.

## Device limits

A mobile-sized desktop viewport is not an iPhone test. Keep physical-device results separate from synthetic fixtures and capability predictions. See [issue #10](https://github.com/avillen/bolognesa/issues/10) for ongoing acceptance evidence and [the playback verification guide](playback-testing.md) for runnable checks.

## Resuming

The account's position in each video file is saved every 15 seconds while it plays, and when it is paused, seeked, hidden or closed; positions under 30 seconds are not saved. Opening the movie or episode again, in any tab or device, offers to continue from that position or start over. Continuing prepares HLS once at that position, and direct playback seeks there after the file's metadata loads. Each version keeps its own position, a reload can lose up to 15 seconds, and reaching the watched threshold clears it. See [decision 0041](decisions/0041-account-playback-position.md).

## When playback stops before starting

An inspection refresh helps when stored decoding facts are missing or stale. It cannot invent color declarations absent from the original file, and is unnecessary when a correction only changes capability handling. The technical-data warning can also appear after all eligible candidates fail browser negotiation; it is not proof that reanalysis will help. After the administrator requests a refresh, the player shows that it is analyzing, retries playback by itself when the analysis finishes, and reports a failed or refused request instead of the original error.

Record the exact warning, device, OS/browser versions and whether playback ever started when reporting a failure. Share a selected episode/movie URL privately; do not publish media paths or library inventories. The explicit original action is an attempt without a compatibility guarantee.
