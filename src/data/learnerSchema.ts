// The student model's contract as the server accepts it (see data/learner.ts). Plain functions
// only, so the browser and the server both run it.

export const MAX_LEARNER_CHARS = 8000
const MAX_DEPTH = 5

// JSON data only (strings, finite numbers, booleans, null, arrays, plain objects) within the depth
// limit: nothing that could carry a function, a cycle or a prototype trick.
function plain(x: unknown, depth: number): boolean {
  if (x === null || typeof x === 'string' || typeof x === 'boolean') return true
  if (typeof x === 'number') return Number.isFinite(x)
  if (depth > MAX_DEPTH || typeof x !== 'object') return false
  if (Array.isArray(x)) return x.every((v) => plain(v, depth + 1))
  const proto = Object.getPrototypeOf(x)
  if (proto !== Object.prototype && proto !== null) return false
  return Object.values(x).every((v) => plain(v, depth + 1))
}

// The student model, if it is a plain JSON object of at most 8,000 characters, nested at most 5
// deep; otherwise null.
export function checkLearner(x: unknown): Record<string, unknown> | null {
  if (!x || typeof x !== 'object' || Array.isArray(x) || !plain(x, 1)) return null
  return JSON.stringify(x).length <= MAX_LEARNER_CHARS ? (x as Record<string, unknown>) : null
}
