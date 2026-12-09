# Music verification

Procedures for controlled browser checks of the persistent music player. Follow the [testing conventions](conventions/testing.md) for test design and the [native setup](../CONTRIBUTING.md#native-development) for local execution. Both checks use the isolated, optional Docker-based screenshot workflow.

`bash scripts/screenshots/run-readme-screenshots.sh --verify-music-host` verifies that the
authenticated root layout renders the persistent player host and public pages do not.
`bash scripts/screenshots/run-readme-screenshots.sh --verify-persistent-music` uses
synthetic media and an isolated database to verify navigation continuity, queue progression
outside Music, socket reconnection, unavailable-track retry, logout cleanup, keyboard
expansion, and a 375px browser viewport. The viewport check runs in desktop Chromium and
does not establish compatibility with real mobile browsers or devices.

The scripts live in `scripts/music/`. Video and FFmpeg procedures are in the [playback verification guide](playback-testing.md).
