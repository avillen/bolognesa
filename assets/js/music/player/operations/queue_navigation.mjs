import {isReadyTrack} from "../model/selection.mjs"
import {selectionFailed} from "../model/playback_state.mjs"

/** Queue use cases share the session's state; they never construct media URLs. */
export function createQueueNavigation({playback, queue, source, commands, selection, transport, notify}) {
  async function moveTo(index, retry = false, goingBack = false) {
    if (!queue.at(index) || (!retry && index === queue.index)) return
    if (!goingBack && playback.state.selected && queue.current()) {
      playback.backstack.push(queue.current().entry_id)
      if (playback.backstack.length > 100) playback.backstack.shift()
    }
    const command = commands.start()
    const track = queue.at(index)
    queue.select(index)
    if (!isReadyTrack(track)) {
      playback.sourceGeneration++
      source.clear()
      playback.state = selectionFailed({...playback.state, selected: null}, "unavailable")
      playback.lastFailed = {type: "queue", queueIndex: index}
      notify()
      return
    }
    // A server-issued route swaps the source without a network wait; a backgrounded iOS
    // home-screen app is suspended once audio stops, so a request after `ended` would stall the queue.
    const authorized = !retry && track.src ? {track, src: track.src} : null
    await selection.authorizeTrack(track.id, track.file_id, index, command, {clearOutgoing: !authorized, authorized})
  }
  function next() {
    const index = queue.nextIndex()
    if (index !== null) return moveTo(index)
  }
  // Skipping ahead behaves like pressing "next" until the entry is current.
  function jumpTo(entryId) {
    const index = queue.upcomingIndexOf(entryId)
    if (index >= 0) return moveTo(index)
  }
  function previous() {
    if (playback.state.selected && source.snapshot().position > 3) {
      selection.restartCurrent()
      notify()
      return
    }
    while (playback.backstack.length) {
      const index = queue.indexOfEntry(playback.backstack.pop())
      if (index >= 0 && index !== queue.index) return moveTo(index, false, true)
    }
  }
  const trackRequest = ({trackId, fileId}) =>
    transport.selectTrack({trackId, fileId}).then(({track, src}) => [{...track, src}])
  function appendRequest(request, {next = false} = {}) {
    return commands.append(request, tracks => {
      if (playback.destroyed) return false
      if (!tracks.length) throw new Error("empty_queue")
      if (queue.index < 0 && playback.state.selected) {
        queue.replace([playback.state.selected])
        queue.select(0)
      }
      tracks.forEach(track => next ? queue.insertNext(track) : queue.append(track))
      notify()
      return true
    })
  }
  return {
    moveTo, next, previous, jumpTo,
    appendTrack({trackId, fileId}) {
      return appendRequest(trackRequest({trackId, fileId}))
    },
    playNext({trackId, fileId}) {
      return appendRequest(trackRequest({trackId, fileId}), {next: true})
    },
    appendAlbum({albumId, libraryId}) {
      return appendRequest(transport.loadAlbum({albumId, libraryId}).then(({tracks}) => tracks))
    },
    removeUpcoming(entryId) { if (queue.removeUpcoming(entryId)) notify() },
    clearUpcoming() {
      commands.resetAppends()
      if (queue.clearUpcoming()) notify()
    },
    moveUpcoming(entryId, direction) { if (queue.moveUpcoming(entryId, direction)) notify() },
  }
}
