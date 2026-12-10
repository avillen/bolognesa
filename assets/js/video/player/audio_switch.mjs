import {filePosition} from "./timeline.mjs"

const serverAudioChange = "bolognesa:serveraudiochange"

/** The `playback_audio` event for a chosen track, at the live whole-file position and play state. */
export const audioSwitch = (video, sessionId, audioIndex) => ({session_id: sessionId, audio_index: audioIndex,
  position_ms: String(Math.floor(filePosition(video) * 1000)), playing: !video.paused})

/**
 * Wraps Video.js's audioTrack feature: each HLS session carries one audio track, so the skin's
 * Audio menu lists the server's tracks and a choice restarts the session. Direct playback keeps
 * the browser's own tracks.
 */
export const serverAudioFeature = native => ({
  ...native,
  state(context) {
    const state = native.state(context)
    return {...state, selectAudioTrack(id) {
      const audio = context.target().media.serverAudio
      return audio ? audio.select(id) : state.selectAudioTrack(id)
    }}
  },
  attach(context) {
    const {media} = context.target
    let nativeList = []
    const publish = () => context.set({audioTrackList: media.serverAudio?.tracks ?? nativeList})
    media.addEventListener(serverAudioChange, publish, {signal: context.signal})
    return native.attach({...context, set(value) {
      nativeList = value.audioTrackList
      publish()
    }})
  },
})

/** Publishes the frame's server tracks (its `data-audio-tracks`) to the skin's Audio menu. */
export function updateServerAudio(video, {audioTracks, sessionId}, pushEvent) {
  const key = audioTracks && `${sessionId}:${audioTracks}`
  // LiveView patches the frame for unrelated reasons; republishing would re-render an open menu.
  if (video.serverAudio?.key === key) return
  video.serverAudio = key ? {key, tracks: JSON.parse(audioTracks),
    select: id => pushEvent("playback_audio", audioSwitch(video, sessionId, id))} : null
  video.dispatchEvent(new Event(serverAudioChange))
}
