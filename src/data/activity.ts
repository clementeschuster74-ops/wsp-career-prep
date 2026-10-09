import type { Chapter } from './curriculum'
import type { Progress } from './progress'
import { chapterOf } from './questions'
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
  const byDay = activityByDay(p)
  // Consecutive days with practice, ending today, or yesterday if today has none yet.
  let streak = 0
  let day = startOfDay(now)
  if (!byDay.has(dayKey(day))) day -= DAY
  while (byDay.has(dayKey(day))) {
    streak++
    day -= DAY
  }
  return {
    answered: count(inRange, 'answered'),
    concepts: count(inRange, 'concepts'),
    activeDays: new Set(inRange.map((e) => dayKey(e.at))).size,
    streak,
    // Whole days since the last practice of any kind, or null if there's none.
    sinceLast: all.length
      ? Math.round((startOfDay(now) - startOfDay(Math.max(...all.map((e) => e.at)))) / DAY)
      : null,
  }
}

export function startOfDay(t: number) {
  const d = new Date(t)
  return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
}
