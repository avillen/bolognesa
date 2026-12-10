import {audioSwitch} from "../player/audio_switch.mjs"

const AudioTrackSelect = {
  mounted() {
    this.onChange = () => {
      const video = document.getElementById(this.el.dataset.videoId)
      if (video) this.pushEvent("playback_audio", audioSwitch(video, this.el.dataset.sessionId, this.el.value))
    }
    this.el.addEventListener("change", this.onChange)
  },
  destroyed() { this.el.removeEventListener("change", this.onChange) },
}

export default AudioTrackSelect
