import { outOf10 } from './drill'
import { dayKey, type MockInterview, type Progress } from './progress'

// Practice over time: every question answered (drills, and mock interview answers, which are saved
// as drill attempts) and every study concept worked through, by local calendar day. Each day is
// worked out from the timestamps saved with progress and from the day counts saved as practice
// happens (progress.activity), whichever is larger: a question keeps only its last few attempts and
// a concept its latest check, so the timestamps alone lose days, and days from before the counts
// were saved have only the timestamps.

export type Day = { answered: number; concepts: number }

const DAY = 86_400_000
export { dayKey }

// A mock interview that counts as practice: finished, with at least one answer. Ending one before
// answering anything saves it as done, but nothing was practiced.
export const mockFinished = (m: Pick<MockInterview, 'done' | 'rounds'>) =>
  m.done && m.rounds.some((r) => r.answers.length > 0)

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
  for (const [key, saved] of Object.entries(p.activity ?? {})) {
    const day = days.get(key) ?? { answered: 0, concepts: 0 }
    const most = {
      answered: Math.max(day.answered, saved.answered),
      concepts: Math.max(day.concepts, saved.concepts),
    }
    if (total(most)) days.set(key, most)
  }
  return days
}

export const total = (d?: Day) => (d ? d.answered + d.concepts : 0)

// Days with any practice, for streaks: answers, study checks, a finished mock interview or a
// finished daily game (data/games), as YYYY-MM-DD keys.
export function practiceDays(p: Progress, byDay = activityByDay(p)) {
  const days = new Set(byDay.keys())
  for (const m of Object.values(p.mocks)) if (mockFinished(m)) days.add(dayKey(m.updatedAt))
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
// The streak's fire builds with the run: stage 1, an ember, from the first day, then one stage up
// every ten days in a row until the eleventh at a hundred; 0 with no run. Home draws them.
export const flameStage = (run: number) => (run < 1 ? 0 : Math.min(1 + Math.floor(run / 10), 11))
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

// The practice days from `from` (a day key) on, with their counts.
const daysFrom = (p: Progress, from: string, byDay = activityByDay(p)) =>
  [...byDay].filter(([key]) => key >= from).map(([, day]) => day)
const sum = (days: Day[], kind: keyof Day) => days.reduce((n, d) => n + d[kind], 0)
// A day `back` calendar days before `t`'s, as a key.
const keyBefore = (t: number, back: number) => {
  const d = new Date(t)
  return dayKey(new Date(d.getFullYear(), d.getMonth(), d.getDate() - back).getTime())
}

// The figures for a range: the last `days` days including today, or everything when null.
export function practiceStats(p: Progress, days: number | null, now = Date.now()) {
  const byDay = activityByDay(p)
  const inRange = daysFrom(p, days === null ? '' : keyBefore(now, days - 1), byDay)
  const last = [...byDay.keys()].sort().at(-1)
  return {
    answered: sum(inRange, 'answered'),
    concepts: sum(inRange, 'concepts'),
    activeDays: inRange.length,
    streak: streaks(practiceDays(p, byDay), now).current,
    // Whole days since the last practice of any kind, or null if there's none.
    sinceLast: last ? Math.round((startOfDay(now) - startOfKey(last)) / DAY) : null,
  }
}

// Practice so far this week (Sunday to today), the unit of the weekly goal.
export function practiceThisWeek(p: Progress, now = Date.now()) {
  return daysFrom(p, keyBefore(now, new Date(now).getDay())).reduce((n, d) => n + total(d), 0)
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

const startOfWeek = (t: number) => startOfDay(t) - new Date(t).getDay() * DAY

const startOfKey = (key: string) => {
  const [y, m, d] = key.split('-').map(Number)
  return new Date(y, m - 1, d).getTime()
}

export function startOfDay(t: number) {
  const d = new Date(t)
  return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
}
