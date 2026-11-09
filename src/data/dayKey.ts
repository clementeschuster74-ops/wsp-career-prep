// A time's local calendar day as YYYY-MM-DD. Its own file so progress.ts can use it without
// loading the practice-statistics chunk (activity.ts).
export const dayKey = (t: number) => {
  const d = new Date(t)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

// A real calendar day as YYYY-MM-DD: 2026-02-30 is not one, though Date would roll it into March.
// Worked out in UTC, so the answer never depends on the time zone.
export const isDay = (x: string) => {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(x)
  if (!m) return false
  const [y, mo, d] = [+m[1], +m[2], +m[3]]
  const date = new Date(Date.UTC(y, mo - 1, d))
  return date.getUTCFullYear() === y && date.getUTCMonth() === mo - 1 && date.getUTCDate() === d
}
