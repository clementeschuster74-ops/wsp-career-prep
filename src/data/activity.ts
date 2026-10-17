import type { Chapter } from './curriculum'
import { outOf10 } from './drill'
import type { Progress } from './progress'
import { chapterOf } from './questionIndex'
import { findLesson } from './sessions'

// Practice over time, from the timestamps already saved with progress: every question answered
// (drills, and mock interview answers, which are saved as drill attempts) and every study concept
// worked through. Days are local calendar days.

export type Day = { answered: number; concepts: number }

const DAY = 86_400_000
export const dayKey = (t: number) => {
  const d = new Date(t)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

// Every practice event: when, what kind, and its topic.
type Event = { at: number; kind: keyof Day; topic?: Chapter }

function events(p: Progress): Event[] {
  const out: Event[] = []
  for (const [id, record] of Object.entries(p.drills)) {
    const topic = chapterOf({ id })
    for (const { at } of record.attempts?.length ? record.attempts : [record])
      out.push({ at, kind: 'answered', topic })
  }
  for (const [lessonId, concepts] of Object.entries(p.sessions)) {
    const topic = findLesson(lessonId)?.chapter
    for (const { at } of Object.values(concepts)) out.push({ at, kind: 'concepts', topic })
  }
  return out
}

export function activityByDay(p: Progress) {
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
// finished daily game (data/games), as YYYY-MM-DD keys.
export function practiceDays(p: Progress) {
  const days = new Set(activityByDay(p).keys())
  for (const m of Object.values(p.mocks)) if (m.done) days.add(dayKey(m.updatedAt))
  for (const g of Object.values(p.games)) days.add(dayKey(g.at))
  return days
}

// Consecutive days with practice: the current run (ending today, or yesterday while today has
// none yet, so a streak isn't shown as broken in the morning) and the longest ever. Days are
// counted on the calendar, so a daylight-saving change can't skip or repeat one.
export function streaks(days: ReadonlySet<string>, now = Date.now()) {
  const today = new Date(now)
  const back = (n: number) =>
    dayKey(new Date(today.getFullYear(), today.getMonth(), today.getDate() - n).getTime())
  let current = 0
  for (let n = days.has(back(0)) ? 0 : 1; days.has(back(n)); n++) current++
  // Days after today don't count (saved data can't be ahead of now)
  const sorted = [...days].filter((k) => k <= back(0)).sort()
  let longest = 0
  let run = 0
  let prev = ''
  for (const key of sorted) {
    const [y, m, d] = key.split('-').map(Number)
    const before = dayKey(new Date(y, m - 1, d - 1).getTime())
    run = prev === before ? run + 1 : 1
    longest = Math.max(longest, run)
    prev = key
  }
  return { current, longest: Math.max(longest, current) }
}

const rangeStart = (days: number | null, now: number) =>
  days === null ? -Infinity : startOfDay(now) - (days - 1) * DAY
const count = (list: Event[], kind: keyof Day) => list.filter((e) => e.kind === kind).length

// What was practiced in a range, by topic, most practiced first.
export function practiceByTopic(p: Progress, days: number | null, now = Date.now()) {
  const from = rangeStart(days, now)
  const byTopic = new Map<Chapter, Event[]>()
  for (const e of events(p))
    if (e.topic && e.at >= from) byTopic.set(e.topic, [...(byTopic.get(e.topic) ?? []), e])
  return [...byTopic]
    .map(([topic, list]) => ({
      topic,
      total: list.length,
      answered: count(list, 'answered'),
      concepts: count(list, 'concepts'),
    }))
    .sort((a, b) => b.total - a.total)
}

// The figures for a range: the last `days` days including today, or everything when null.
export function practiceStats(p: Progress, days: number | null, now = Date.now()) {
  const all = events(p)
  const inRange = all.filter((e) => e.at >= rangeStart(days, now))
  return {
    answered: count(inRange, 'answered'),
    concepts: count(inRange, 'concepts'),
    activeDays: new Set(inRange.map((e) => dayKey(e.at))).size,
    streak: streaks(practiceDays(p), now).current,
    // Whole days since the last practice of any kind, or null if there's none.
    sinceLast: all.length
      ? Math.round((startOfDay(now) - startOfDay(Math.max(...all.map((e) => e.at)))) / DAY)
      : null,
  }
}

// Practice so far this week (Sunday to today), the unit of the weekly goal.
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
      out[i].total += outOf10(a.points, a.helped, a.delivery)
      out[i].answers++
    }
  return out.map((w) => ({
    start: w.start,
    answers: w.answers,
    average: w.answers ? w.total / w.answers : null,
  }))
}

const startOfWeek = (t: number) => startOfDay(t) - new Date(t).getDay() * DAY

export function startOfDay(t: number) {
  const d = new Date(t)
  return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
}

const STEPS: Record<string, number> = { ArrowUp: -1, ArrowDown: 1, ArrowLeft: -7, ArrowRight: 7 }

// The practice grid's keyboard: the day a key moves focus to from day `i`, where days `first` to
// `last` (today) are shown. Arrows stop at the edges, Home is the first day shown, End is today;
// null for other keys.
export function nextDay(key: string, i: number, first: number, last: number) {
  if (key === 'Home') return first
  if (key === 'End') return last
  if (!(key in STEPS)) return null
  const to = i + STEPS[key]
  return to < first ? i : Math.min(last, to)
}
