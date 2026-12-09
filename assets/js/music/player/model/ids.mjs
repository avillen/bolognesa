/** A server-issued numeric identifier: a positive integer a number can represent exactly. */
export const isPositiveId = value => Number.isSafeInteger(value) && value > 0
