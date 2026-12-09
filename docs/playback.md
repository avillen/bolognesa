# Video compatibility

Bolognesa checks the browser's reported support for each selected file before loading media. A format being eligible below does not guarantee playback on every device. Container, exact codec/profile/level, pixel format, resolution, audio and the browser's available playback APIs all matter.

## Delivery and format limits

| Delivery | Eligible input and behavior |
| --- | --- |
| Original file | MP4/MOV or Matroska/WebM with exact recognized H.264/HEVC and optional AAC-LC identifiers, unambiguous tracks, and a positive browser test. Matroska is not automatically playable on iPhone. Other originals can be tried explicitly without a compatibility promise. |
| HLS remux | Copy H.264 Constrained Baseline, Main or High, level 4.1 or lower, 8-bit yuv420p, up to 1920×1080 at 30 fps. HEVC is copied as described below. Audio is absent, AAC-LC, implicitly signalled HE-AAC or MP3, mono/stereo at 32, 44.1 or 48 kHz, when the browser confirms the copied codec. |
| HLS audio conversion | Preserve eligible H.264 or HEVC (see below) video and convert selected audio to AAC-LC stereo, 48 kHz, 128 kbps. This handles audio that cannot be copied, such as AC-3, E-AC-3, DTS or HE-AACv2, and copied audio the browser rejects. |
| HLS video/full conversion | Used only when video cannot be copied (copied HEVC is preferred when the browser supports it). Requires known SDR source facts, or untagged 8-bit yuv420p H.264, untagged HEVC Main (8-bit) or Main 10 and legacy codecs such as Xvid/DivX. Encode H.264 Constrained Baseline level 4.1, 8-bit yuv420p, up to 1920×1080 and 30 fps (higher rates are halved or divided evenly), with an 8 Mbps video maximum; copy eligible AAC or convert audio as needed. |
| HEVC | Original delivery needs a positive exact browser test. Main and Main 10 SDR video up to 1920×1080 and level 4.1 (any frame rate that level allows, such as 1080p50) can be copied into HLS with fMP4 segments (`hvc1`) while audio is copied as AAC or converted to AAC-LC, when the browser positively supports that HEVC. Otherwise known-SDR and untagged Main or Main 10 sources are encoded to H.264 under the video-conversion limits above. Matroska files inspected before HEVC copy was available need a new inspection. |
| HDR conversion | Unavailable. No HDR/Dolby Vision conversion or tone mapping. |

Copied video with a known average bitrate above 8 Mbps is excluded. Missing average bitrates remain unknown. Video copying may preserve absent color declarations; explicitly unsupported color/HDR declarations exclude it. Video encoding requires known SDR color facts, or 8-bit yuv420p video in H.264 (with a known profile) or a legacy codec such as MPEG-4 Part 2 (Xvid/DivX), MS-MPEG-4, MPEG-1/2, H.263, FLV1, WMV or VC-1, or HEVC Main (yuv420p, 8-bit) or Main 10 (yuv420p10le, 10-bit); HDR10 and HLG declare their transfer, so absent declarations on those sources are treated as SDR (an unlabelled HDR source would look washed out). Present declarations must still be SDR-safe. There is no subtitle burn-in or track selector; HLS uses the first non-cover video and first audio stream.

The least expensive positively supported delivery wins, skipping deliveries the browser predicts will stutter when a smoother one is supported. HLS.js requires exact MediaSource codec support; native HLS requires a recognized playlist type and positive exact stream-codec support. For a generic playlist MIME, WebKit's `maybe` recognizes the transport; exact stream codecs must still return `probably`. Uncertain codec support does not silently become supported.

One shared conversion/remux session is available. Preparation, storage, authorization and cleanup limits still apply. Browser predictions do not prove actual decoding or network throughput.

## Device evidence

| Browser/device | Actual evidence | Status / limit |
| --- | --- | --- |
| Desktop Chrome 156.0.8078.81 | Synthetic source-derived FFmpeg/HLS and production player checks, including Main 3.1/720p25 and Main 4.1/1080p30 with audio conversion | Verified for those fixtures and the documented desktop test matrix; not every file. |
| Physical iPhone, Chrome (WebKit) and Safari | Production deployment over native HLS: H.264 High 4.1 1920×800 remux and audio-converted episodes, startup, checkpoint restore after reload, natural end and automatic next episode | Before `daffae6`, both browsers reloaded the page after about seven minutes of playback (time slider re-rendered every animation frame). After it, one continuous 15-minute episode in Chrome played to its end without a reload. Not every file, iOS version or device. |
| Local Playwright WebKit build 2140 | Generic HLS MIME returns `maybe`; exact Main 4.0/AAC-LC MP4 codecs return `probably` | Reproduces the pre-correction rejection; the corrected probe accepts native HLS and a synthetic Main 4.1/1080p30 + AAC fixture advances through native HLS without a media error. This macOS test engine does not certify iPhone playback. |

A mobile-sized desktop viewport is not an iPhone test. Keep physical-device results separate from synthetic fixtures and capability predictions. See [issue #10](https://github.com/avillen/bolognesa/issues/10) for ongoing acceptance evidence and [the playback verification guide](playback-testing.md) for runnable checks.

## When playback stops before starting

An inspection refresh helps when stored decoding facts are missing or stale. It cannot invent color declarations absent from the original file, and is unnecessary when a correction only changes capability handling. The technical-data warning can also appear after all eligible candidates fail browser negotiation; it is not proof that reanalysis will help. After the administrator requests a refresh, the player shows that it is analyzing, retries playback by itself when the analysis finishes, and reports a failed or refused request instead of the original error.

Record the exact warning, device, OS/browser versions and whether playback ever started when reporting a failure. Share a selected episode/movie URL privately; do not publish media paths or library inventories. The explicit original action is an attempt without a compatibility guarantee.
