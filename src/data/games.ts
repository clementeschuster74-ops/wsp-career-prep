import type { Role } from './curriculum'
import { dayKey } from './activity'
import { askTierOf, inPrep } from './relevance'
import type { Question } from './questionMeta'
import groupItPuzzles from './games/group-it.json'

// The daily brain teasers (Questions > Brain Teasers): quick puzzles on the same material as the
// drills, one of each a day, the same for everyone that day. They earn badges and count toward the
// practice streak, but never toward readiness: recognizing terms isn't answering out loud.
//
//   Group It   16 terms, four hidden groups of four; find them with at most four mistakes.
//   Order Up   put an answer framework's steps in order, three questions a day.

export type GameId = 'group-it' | 'order-up'
export const GAMES: { id: GameId; name: string; blurb: string }[] = [
  {
    id: 'group-it',
    name: 'Group It',
    blurb: 'Sixteen terms, four hidden groups. Find them before you make four mistakes.',
  },
  {
    id: 'order-up',
    name: 'Order Up',
    blurb: 'Put the steps of three interview answers in the order you’d say them.',
  },
]

// Day 1 is the first day of the games (a Monday); each day after gets the next puzzle, looping when
// they run out. Days are the student's local calendar days.
// Set to the launch week before launch; a few weeks back for now, so the archive has weeks in it.
const START = new Date(2026, 8, 7)
const DAY = 86_400_000
const midnight = (t: number) => {
  const d = new Date(t)
  return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
}
const fromKey = (key: string) => {
  const [y, m, d] = key.split('-').map(Number)
  return new Date(y, m - 1, d).getTime()
}
// A day's puzzle number, from its YYYY-MM-DD key (or today).
export function dayNumber(key: string = dayKey(Date.now())) {
  return Math.max(1, Math.round((fromKey(key) - START.getTime()) / DAY) + 1)
}
export const today = (now = Date.now()) => dayKey(now)
// The week (Monday to Sunday) holding a moment, as YYYY-MM-DD keys.
export function weekDays(now = Date.now()) {
  const t = midnight(now)
  const monday = t - ((new Date(t).getDay() + 6) % 7) * DAY
  return Array.from({ length: 7 }, (_, i) => dayKey(monday + i * DAY + DAY / 2))
}
// Every week with puzzles so far, newest first, each as its Monday's key: the archive.
export function pastWeeks(now = Date.now()) {
  const weeks: string[] = []
  for (let t = fromKey(weekDays(now)[0]); t >= START.getTime(); t -= 7 * DAY)
    weeks.push(dayKey(t + DAY / 2))
  return weeks
}
export const weekOf = (key: string) => weekDays(fromKey(key) + DAY / 2)
// Whether a day's puzzles are open yet (no peeking ahead).
export const isOpen = (key: string, now = Date.now()) => fromKey(key) <= midnight(now)

// A small seeded random, so a day's shuffles are the same on every visit and for everyone.
function seeded(seed: number) {
  let s = seed >>> 0
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0
    return s / 2 ** 32
  }
}
export function shuffle<T>(items: T[], seed: number) {
  const rand = seeded(seed)
  const out = [...items]
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1))
    ;[out[i], out[j]] = [out[j], out[i]]
  }
  return out
}

// ---- Group It
export type Group = { label: string; words: string[]; why: string }
export type GroupItPuzzle = { groups: Group[] }
// Five puzzles for now, so they loop every five days; about 365 are needed for a year (upstream's
// plan for the content is in the merge plan, M7).
const PUZZLES = groupItPuzzles as GroupItPuzzle[]
export function groupItFor(day: number) {
  const puzzle = PUZZLES[(day - 1) % PUZZLES.length]
  // Groups go easiest first as listed; the tiles start shuffled
  const tiles = shuffle(
    puzzle.groups.flatMap((g) => g.words),
    day * 7919,
  )
  return { puzzle, tiles }
}
export const MAX_MISTAKES = 4

// ---- Order Up
// Three questions with a 3- or 4-step framework, from the role's always-asked ones (else the
// always- and usually-asked), picked for the day. `questions` are full questions: the framework is
// on the answer side, which loads apart from the question index.
export function orderUpFor(role: Role, day: number, questions: readonly Question[]) {
  const usable = (x: Question) => (x.framework?.length ?? 0) >= 3 && inPrep(role, x)
  const always = questions.filter((x) => usable(x) && askTierOf(role, x) === 'always')
  const pool = always.length >= 9 ? always : questions.filter(usable)
  return shuffle(pool, day * 104729)
    .slice(0, 3)
    .map((x, i) => {
      // Played without the words that give the order away; the answer key keeps them
      const steps = x.framework!.map(withoutCue)
      return {
        question: x,
        framework: x.framework!,
        steps,
        shuffled: shuffleUntilChanged(steps, day * 31 + i),
      }
    })
}

// Frameworks say "Lead with…", "Close with…", "Add…" and "Income statement first:", which would
// give the order away.
const CUES = [
  /\s+(first|next|last|then|finally)(?=\s*:)/i,
  /^(close|finish|end|wrap up)( it)? (with|by|on)\s*:?\s*/i,
  /^(start|lead|open|begin)( it)? (with|by|on)\s*:?\s*/i,
  /^answer first\s*:?\s*/i,
  /^(then|next|first|finally|last|after that),?\s+/i,
  /^move (on )?to\s+/i,
  /^add( that)?\s+/i,
]
export function withoutCue(step: string) {
  let out = step
  for (let k = 0; k < 3; k++) for (const re of CUES) out = out.replace(re, '')
  out = out.trim()
  return out ? out.charAt(0).toUpperCase() + out.slice(1) : step
}
// A shuffle that never leaves the steps already in order.
function shuffleUntilChanged(steps: string[], seed: number) {
  for (let k = 0; k < 10; k++) {
    const out = shuffle(steps, seed + k)
    if (out.some((s, i) => s !== steps[i])) return out
  }
  return [...steps].reverse()
}
