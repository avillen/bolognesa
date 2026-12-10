/** Whole-file position in seconds: the HLS session offset plus the native time within it. */
export const filePosition = (video, currentTime = video.currentTime) =>
  (video.fileTimeline?.offset || 0) + currentTime

// Progress-only updates while playing; seeks, pauses and duration changes pass immediately.
const progressStep = 0.25

// Video.js sees file time, while the native video sees only the current FFmpeg session.
export const fileTimeFeature = native => ({
  ...native,
  state(context) {
    const state = native.state(context)
    return {...state, async seek(time) {
      const {media} = context.target()
      const timeline = media.fileTimeline
      if (!timeline) return state.seek(time)
      if (!Number.isFinite(time) || !timeline.duration || timeline.pending) return 0
      const position = Math.max(0, Math.min(time, timeline.duration))
      context.set({currentTime: position, seeking: true})
      // Video.js also seeks while dragging; the frame commits that position on release.
      if (media.scrub) media.scrub.position = position
      else timeline.seek(position)
      return position
    }}
  },
  attach(context) {
    let shownTime = null
    return native.attach({...context, set(value) {
      // Playback polls currentTime every animation frame and each update re-renders the whole
      // time slider; WebKit retains memory from that churn until iOS discards the page.
      if ("currentTime" in value) {
        if (Object.keys(value).length === 1 && Math.abs(value.currentTime - shownTime) < progressStep) return
        shownTime = value.currentTime
      }
      const timeline = context.target.media.fileTimeline
      if (!timeline) return context.set(value)
      if (timeline.pending) return
      const next = {...value}
      if ("currentTime" in next) next.currentTime = Math.min(timeline.duration || Infinity,
        timeline.offset + Math.max(0, next.currentTime || 0))
      if ("duration" in next) next.duration = timeline.duration
      context.set(next)
    }})
  },
})

export const fileBufferFeature = native => ({
  ...native,
  attach(context) {
    return native.attach({...context, set(value) {
      const timeline = context.target.media.fileTimeline
      if (!timeline) return context.set(value)
      context.set({
        buffered: value.buffered.map(([start, end]) => [
          start + timeline.offset, Math.min(timeline.duration || Infinity, end + timeline.offset),
        ]),
        seekable: timeline.duration ? [[0, timeline.duration]] : [],
      })
    }})
  },
})
