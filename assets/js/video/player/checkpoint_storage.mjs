// Largest position or duration, in milliseconds, that the server accepts as a 32-bit integer.
export const maxMs = 2147483647
// A stored checkpoint or diagnostic history is only a hint for this long.
export const storedLifetimeMs = 12 * 60 * 60 * 1000

export function browserStorage() {
  try { return sessionStorage } catch { return null }
}

export function clampMs(value) {
  return Math.max(0, Math.min(maxMs, Math.floor(value)))
}
