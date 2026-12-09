import {getBrowserRuntime} from "../../browser_runtime.mjs"
import {connectMusicActions} from "./audio_player/action_listener.mjs"

// Play buttons outside the music screen, such as the recent albums on the home page.
export default {
  mounted() {
    const session = getBrowserRuntime()?.musicSession
    if (session) this.stop = connectMusicActions(this.el, session)
  },
  destroyed() {
    this.stop?.()
  },
}
