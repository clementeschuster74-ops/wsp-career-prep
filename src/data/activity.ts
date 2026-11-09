import { dayKey } from './dayKey'
import { outOf10 } from './drill'
import type { Progress } from './progress'

// Practice over time, from the timestamps already saved with progress: every question answered
// (drills, and mock interview answers, which are saved as drill attempts) and every study concept
// worked through. Days are local calendar days.

export type Day = { answered: number; concepts: number }

const DAY = 86_400_000

// Every practice event: when, and what kind.
type Event = { at: number; kind: keyof Day }

function events(p: Progress): Event[] {
  const out: Event[] = []
  for (const record of Object.values(p.drills))
    for (const { at } of record.attempts?.length ? record.attempts : [record])
      out.push({ at, kind: 'answered' })
  for (const concepts of Object.values(p.sessions))
    for (const { at } of Object.values(concepts)) out.push({ at, kind: 'concepts' })
  return out
}

function activityByDay(p: Progress) {
  const days = new Map<string, Day>()
  for (const e of events(p)) {
    const key = dayKey(e.at)
    const day = days.get(key) ?? { answered: 0, concepts: 0 }
    day[e.kind]++
    days.set(key, day)
  }
  return days
}

export const total = (d?: Day) => (d ? d.answered + d.concepts : 0)

// Days with any practice, for streaks: answers, study checks, a finished mock interview or a
// finished daily game (data/games), as YYYY-MM-DD keys. The days saved as they happened
// (progress.days) outlast the attempts they came from, which are pruned.
export function practiceDays(p: Progress) {
  const days = new Set([...activityByDay(p).keys(), ...Object.keys(p.days ?? {})])
  for (const m of Object.values(p.mocks)) if (m.done) days.add(dayKey(m.updatedAt))
  for (const g of Object.values(p.games)) days.add(dayKey(g.at))
  return days
}

// Consecutive days with practice: the current run (ending today, or yesterday while today has
// none yet, so a streak isn't shown as broken in the morning) and the longest ever. Days are
// counted on the calendar, so a daylight-saving change can't skip or repeat one.
// Streak freezes repair a break on their own: every FREEZE_EVERY days in a row earns one (up to
// FREEZE_MAX held), and a missed day spends one, so the run carries on over it (that day adds
// nothing to it). All of it is worked out from the practice days, so nothing more is saved and
// every place that shows a streak agrees. `freeze` false counts plain runs (the daily puzzle).
export const FREEZE_EVERY = 7
export const FREEZE_MAX = 2
export function streakState(days: ReadonlySet<string>, now = Date.now(), freeze = true) {
  const today = new Date(now)
  const todayKey = dayKey(today.getTime())
  // Days after today don't count (saved data can't be ahead of now)
  const first = [...days].filter((k) => k <= todayKey).sort()[0]
  const frozen = new Set<string>()
  let current = 0
  let longest = 0
  let freezes = 0
  let earning = 0
  if (first) {
    const [y, m, d] = first.split('-').map(Number)
    for (let i = 0; ; i++) {
      const key = dayKey(new Date(y, m - 1, d + i).getTime())
      if (key > todayKey) break
      if (days.has(key)) {
        longest = Math.max(longest, ++current)
        if (freeze && ++earning === FREEZE_EVERY) {
          earning = 0
          freezes = Math.min(FREEZE_MAX, freezes + 1)
        }
      } else if (key === todayKey) {
        // Today isn't over: the run stands until it is
      } else if (current > 0 && freezes > 0) {
        freezes--
        frozen.add(key)
      } else {
        current = 0
        earning = 0
      }
    }
  }
  // How many more days in a row earn the next freeze; 0 while holding the most
  const toNext = freeze && freezes < FREEZE_MAX ? FREEZE_EVERY - earning : 0
  return { current, longest, freezes, frozen, toNext }
}
export function streaks(days: ReadonlySet<string>, now = Date.now(), freeze = true) {
  const { current, longest } = streakState(days, now, freeze)
  return { current, longest }
}

// Where the last `days` calendar days, today included, begin; counted on the calendar so a
// daylight-saving change can't make the range an hour short or long.
const rangeStart = (days: number | null, now: number) => {
  if (days === null) return -Infinity
  const d = new Date(now)
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() - (days - 1)).getTime()
}
const count = (list: Event[], kind: keyof Day) => list.filter((e) => e.kind === kind).length

// The figures for a range: the last `days` days including today, or everything when null. The days
// practiced (and so the streak and the time since the last) are counted as practiceDays counts them,
// so every place that shows them agrees.
export function practiceStats(p: Progress, days: number | null, now = Date.now()) {
  const start = rangeStart(days, now)
  const inRange = events(p).filter((e) => e.at >= start)
  const active = practiceDays(p)
  // Days after today don't count (saved data can't be ahead of now)
  const practiced = [...active].filter((k) => k <= dayKey(now)).sort()
  const first = days === null ? '' : dayKey(start)
  const last = practiced.at(-1)?.split('-').map(Number)
  return {
    answered: count(inRange, 'answered'),
    concepts: count(inRange, 'concepts'),
    activeDays: practiced.filter((k) => k >= first).length,
    streak: streaks(active, now).current,
    // Whole days since the last practice of any kind, or null if there's none.
    sinceLast: last
      ? Math.round((startOfDay(now) - new Date(last[0], last[1] - 1, last[2]).getTime()) / DAY)
      : null,
  }
}

// Practice so far this week (Sunday to today), the unit of the weekly goal: every answer and
// concept still saved. Only the last few attempts at a question are kept, so a question drilled
// more often than that in a week counts as many as are kept.
export function practiceThisWeek(p: Progress, now = Date.now()) {
  const from = startOfWeek(now)
  return events(p).filter((e) => e.at >= from).length
}

// Average drill score (out of 10) for each of the last `weeks` weeks, oldest first, with how many
// scored answers it rests on; null for a week without any. Mock interview answers count too.
export function scoreByWeek(p: Progress, weeks = 12, now = Date.now()) {
  const first = startOfWeek(now) - (weeks - 1) * 7 * DAY
  const out = Array.from({ length: weeks }, (_, i) => ({
    start: first + i * 7 * DAY,
    total: 0,
    answers: 0,
  }))
  for (const record of Object.values(p.drills))
    for (const a of record.attempts ?? []) {
      // Rounded: a daylight-saving change makes some weeks an hour long or short.
      const i = Math.round((startOfWeek(a.at) - first) / (7 * DAY))
      if (i < 0 || i >= weeks || !a.points.length) continue
      out[i].total += outOf10(a.points, a.helped, a.delivery, a.hinted)
      out[i].answers++
    }
  return out.map((w) => ({
    start: w.start,
    answers: w.answers,
    average: w.answers ? w.total / w.answers : null,
  }))
}

// Sunday of t's week, at midnight; counted on the calendar, so a daylight-saving week starts at
// midnight too, not an hour off.
const startOfWeek = (t: number) => {
  const d = new Date(t)
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() - d.getDay()).getTime()
}

export function startOfDay(t: number) {
  const d = new Date(t)
  return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
}
