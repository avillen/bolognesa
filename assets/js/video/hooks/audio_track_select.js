import {filePosition} from "../player/timeline.mjs"

/** Sends the chosen audio track with the live position, so the restarted stream resumes there. */
const AudioTrackSelect = {
  mounted() {
    this.onChange = () => {
      const video = document.getElementById(this.el.dataset.frameId)?.querySelector("video")
      if (!video) return
      const positionMs = Math.floor(filePosition(video) * 1000)
      this.pushEvent("playback_audio", {session_id: this.el.dataset.sessionId, audio_index: this.el.value,
        position_ms: String(positionMs), playing: String(!video.paused)})
    }
    this.el.addEventListener("change", this.onChange)
  },
  destroyed() { this.el.removeEventListener("change", this.onChange) },
}

export default AudioTrackSelect
