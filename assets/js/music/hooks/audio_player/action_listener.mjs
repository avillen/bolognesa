import {parseMusicAction, executeMusicAction, isQueueAction} from "./actions.mjs"

/**
 * Runs `data-music-action` buttons inside `root` on the document session. The capture phase
 * keeps other click handlers from also acting on them. `onAction(button)` runs before the
 * command; `onQueueResult(operation)` receives the result of queue commands.
 */
export function connectMusicActions(root, session, {onAction, onQueueResult} = {}) {
  const listener = event => {
    const button = event.target.closest?.("[data-music-action]")
    if (!button || !root.contains(button)) return
    const command = parseMusicAction(button)
    if (!command) return
    onAction?.(button)
    event.preventDefault()
    event.stopImmediatePropagation()
    const operation = executeMusicAction(session, command)
    if (isQueueAction(command)) onQueueResult?.(operation)
  }
  root.addEventListener("click", listener, true)
  return () => root.removeEventListener("click", listener, true)
}
