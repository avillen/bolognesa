# Architecture decisions

[Conventions](../conventions/backend.md) describe current rules. These records explain significant choices and their accepted costs. When a decision changes, mark the old record as superseded and link the replacement; update the current convention too.

| Record | Status | Decision |
| --- | --- | --- |
| [0001](0001-architecture-foundation.md) | Accepted | One Phoenix application, bounded contexts, domain independent of Ecto |
| [0002](0002-initial-access.md) | Accepted, extended by 0033 and 0034 | One-time administrator setup and revocable sessions |
| [0003](0003-recoverable-library-scans.md) | Accepted | Durable PostgreSQL-backed scans with per-attempt generations |
| [0004](0004-technical-media-inspection.md) | Accepted | Durable revision-based inspection through an outbox |
| [0005](0005-catalog-identification.md) | Partially superseded by 0012 and 0019 | TMDb matching, review, and protected manual correction |
| [0006](0006-authorized-direct-playback.md) | Accepted | Reauthorized direct delivery with descriptor validation and byte ranges |
| [0007](0007-project-owned-documentation.md) | Accepted; refined for public use | Documentation organized by purpose and maintained in English |
| [0008](0008-global-persistence-schemas.md) | Accepted | Shared Ecto schemas in a global persistence namespace |
| [0009](0009-domain-results-from-repositories.md) | Accepted | Domain models returned from repositories |
| [0010](0010-context-owned-models.md) | Accepted | Each context owns its models and read projections |
| [0011](0011-live-transcoding.md) | Implemented | Optional FFmpeg/HLS compatible playback |
| [0012](0012-catalog-entry-identity.md) | Ownership superseded by 0019 | Shared catalog identity and atomic identification writes |
| [0013](0013-series-and-multiple-episode-associations.md) | Implemented locally | Series hierarchy and ordered multi-episode file associations |
| [0014](0014-parallel-port-infrastructure-categories.md) | Implemented locally | Parallel categories for ports and adapters |
| [0015](0015-domain-concept-directories.md) | Implemented | Domain directories by concept type |
| [0016](0016-user-locale-and-settings.md) | Implemented | Per-account language preference and settings |
| [0017](0017-generic-linux-compose-deployment.md) | Implemented | Configurable generic Linux Compose deployment |
| [0018](0018-local-music-catalog.md) | Implemented | Local music identity, durable inspection handoff, and direct audio |
| [0019](0019-content-context-boundaries.md) | Implemented and reviewed | Content-owned Movies, Series, and Music contexts |
| [0020](0020-direct-durable-jobs.md) | Implemented locally | Atomic request/job creation without intermediate inspection, Music or video outboxes |
| [0021](0021-optional-prometheus-metrics.md) | Implemented and deployed; dashboard publication superseded by 0026 | Opt-in PromEx export and Alloy remote write without a required external service |
| [0022](0022-optional-loki-logs.md) | Implemented and activated | Opt-in application-only Loki forwarding through an isolated Alloy service |
| [0023](0023-project-overview-monitoring.md) | Dashboard layout and publication superseded by 0026 | Context overview with sparse-traffic timings, bounded LiveView/Playback metrics and optional Docker resources |
| [0024](0024-tab-playback-recovery.md) | Checkpoints superseded by 0041; diagnostics implemented and deployed, target-device checks pending | Same-tab video checkpoints and bounded page/transport diagnostics |
| [0025](0025-consecutive-episode-parts.md) | Implemented locally | Ordered physical parts sharing one provider episode, part entries and continuation |
| [0026](0026-dashboard-as-code-publication.md) | Implemented and published | Minimal overview generated from a declarative spec and published explicitly by API |
| [0027](0027-persistent-music-player.md) | Implemented locally; target-device checks pending | Document-owned playback session and authenticated cross-screen music continuity |
| [0028](0028-context-owned-browser-modules.md) | Implemented | Context-owned browser layers, explicit operations and one playback state owner |
| [0029](0029-series-watched-entries.md) | Implemented locally | Account-owned watched season entries, file-independent identity and playback observation |
| [0030](0030-shared-identification-jobs.md) | Implemented locally | Shared Movies and Series job mechanics without shared business rules |
| [0031](0031-copied-ui-components.md) | Implemented | SaladUI Button, Card and Alert copied in, adapted to the house and mapped onto the dark palette tokens |
| [0032](0032-movies-watched-state.md) | Implemented locally | Account-owned watched movies, file-independent and recorded with the shared 0029 threshold |
| [0033](0033-member-accounts.md) | Implemented locally | Administrator-created member accounts with a generated initial password handed over in person |
| [0034](0034-qr-code-device-pairing.md) | Implemented locally | QR code sign-in confirmed from a signed-in device, without server-side pairing state |
| [0035](0035-tv-remote-navigation.md) | Implemented locally | Arrow-key navigation by zones, a Back key that closes before going back, and a `tv` layout variant |
| [0036](0036-per-account-play-counts.md) | Superseded by 0038 | One play count per account and song, series entry or movie; only observed playbacks count, manual marks do not |
| [0037](0037-audio-track-selection.md) | Implemented locally | One audio track per plan, chosen in the player; switching restarts the attempt at the current position, without HLS audio renditions |
| [0038](0038-per-play-history.md) | Implemented locally | Append-only per-context play history; counts and last played dates derive from it and survive unmarking |
| [0039](0039-manrope-typeface.md) | Implemented locally | Manrope served from the app for titles and text, with fixed weights and letter spacing for titles |
| [0040](0040-library-deletion.md) | Implemented locally | Hard library deletion in one locked transaction, refused while work or playback is active; only orphaned movies and series go with it |
| [0041](0041-account-playback-position.md) | Implemented locally | One saved video position per account and file, offered as Continue or Start over and cleared once watched |
| [0042](0042-embedded-subtitles.md) | Implemented locally | Embedded text subtitles extracted once per file revision in the background, stored as WebVTT and served with the video's authorization |
| [0043](0043-sidecar-subtitles.md) | Implemented locally | `.srt` and `.vtt` files next to a video, found by the scan, converted once per file version and offered like embedded tracks |
