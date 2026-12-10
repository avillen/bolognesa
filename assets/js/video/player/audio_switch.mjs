import {filePosition} from "./timeline.mjs"

/** The `playback_audio` event for a chosen track, at the live whole-file position and play state. */
export const audioSwitch = (video, sessionId, audioIndex) => ({session_id: sessionId, audio_index: audioIndex,
  position_ms: String(Math.floor(filePosition(video) * 1000)), playing: String(!video.paused)})
