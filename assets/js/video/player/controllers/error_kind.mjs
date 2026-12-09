/** Source-not-supported (4) also occurs for failed downloads; only decode (3) is conclusive. */
export function mediaErrorKind(error) {
  if (error?.code === 3) return "media"
  if (error?.code === 2) return "network"
  if (error?.code === 1) return "aborted"
  return "unknown"
}

/** The LiveView error kind for a fatal hls.js error, by its documented error type. */
export function hlsErrorKind(data) {
  if (data?.type === "mediaError") return "media"
  if (data?.type === "networkError") return "network"
  return "unknown"
}
