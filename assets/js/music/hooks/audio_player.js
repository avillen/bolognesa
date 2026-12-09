import {getBrowserRuntime} from "../../browser_runtime.mjs"
import {isPositiveId} from "../player/model/ids.mjs"
import {closeMenus, closeMenusOutside} from "../player/ui/menus.mjs"
import {connectTrackRows} from "./audio_player/track_list.mjs"

import {connectMusicActions} from "./audio_player/action_listener.mjs"

export default {
  mounted() {
    this.showQueueFeedback = (feedback, message) => {
      if (!feedback) return
      feedback.textContent = message
      feedback.dataset.visible = "true"
      clearTimeout(this.feedbackTimer)
      this.feedbackTimer = setTimeout(() => {
        feedback.textContent = ""
        delete feedback.dataset.visible
      }, 3000)
    }
    this.session = getBrowserRuntime()?.musicSession
    if (!this.session) return
    this.trackRows = connectTrackRows(this.el.querySelector("#music-tracks"), this.session)
    let revision
    this.stopActivityUpdates = this.session.subscribe(snapshot => {
      if (revision !== undefined && snapshot.activityRevision !== revision && isPositiveId(snapshot.activityTrackId)) this.pushEvent("listening-activity", {track_id: snapshot.activityTrackId})
      revision = snapshot.activityRevision
    })
    this.stopMusicActions = connectMusicActions(this.el, this.session, {
      onAction: button => {
        const menu = button.closest?.("details")
        closeMenus(this.el, {keep: menu})
        if (menu) { menu.open = false; menu.querySelector("summary")?.focus() }
      },
      onQueueResult: operation => {
        const feedback = this.el.querySelector("#music-queue-feedback")
        operation.then(added => {
          if (added && feedback) this.showQueueFeedback(feedback, feedback.dataset.added)
        }).catch(() => {
          if (feedback) this.showQueueFeedback(feedback, feedback.dataset.failed)
        })
      },
    })

    this.onMenuDismiss = event => {
      if (event.type === "click") closeMenusOutside(this.el, event.target)
      else if (event.key === "Escape" && closeMenus(this.el, {restoreFocus: true})) {
        event.stopPropagation()
        event.preventDefault()
      }
    }
    this.el.ownerDocument?.addEventListener("click", this.onMenuDismiss)
    this.el.ownerDocument?.addEventListener("keydown", this.onMenuDismiss)
  },
  updated() {
    this.trackRows?.sync()
  },
  destroyed() {
    clearTimeout(this.feedbackTimer)
    this.el.ownerDocument?.removeEventListener("click", this.onMenuDismiss)
    this.el.ownerDocument?.removeEventListener("keydown", this.onMenuDismiss)
    this.stopMusicActions?.()
    this.trackRows?.destroy()
    this.stopActivityUpdates?.()
    this.session = null
  },
}
