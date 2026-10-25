import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { resultLine, resultTag, weekday, longDate, weekRange } from '@/components/games/gameText'
import { ROLES } from '@/data/curriculum'
import {
  dayNumber,
  groupItFor,
  isOpen,
  orderUpFor,
  pastWeeks,
  shuffle,
  weekDays,
  weekOf,
  withoutCue,
} from '@/data/games'
import groupItPuzzles from '@/data/games/group-it.json'
import { TOPIC_QUESTIONS } from '@/data/questions'

// Real outputs of the web's games.ts for the native parity test (Apple/Tests/GamesParityTests.swift):
// Group It's puzzle and tile order for a set of days, Order Up's three questions, step order and
// cue-stripped text for every role, the shuffle itself, and the week, day-number and open rules.
// Run in UTC. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/games.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const DAYS = [...Array.from({ length: 12 }, (_, i) => i + 1), 40, 365]
const all = Object.values(TOPIC_QUESTIONS).flat()

// Moments as local components (month 0-based), the way the web's tests build them.
const NOWS: [number, number, number, number][] = [
  [2026, 9, 9, 15], // a Friday in the fifth week
  [2026, 9, 5, 0], // a Monday at midnight
  [2026, 9, 11, 23], // the Sunday that ends the week
  [2026, 8, 7, 9], // day 1
  [2026, 8, 6, 9], // the day before it
  [2026, 9, 1, 0],
  [2026, 11, 31, 12],
]
const KEYS = ['2026-08-01', '2026-09-06', '2026-09-07', '2026-09-08', '2026-10-07', '2026-10-09', '2026-10-10', '2026-12-31', '2027-03-01']

test('writes the games goldens', () => {
  out('games.json', {
    start: '2026-09-07',
    puzzles: groupItPuzzles,
    shuffle: [0, 1, 5, 7919, 104729, 4294967295].map((seed) => ({
      seed,
      out: shuffle(Array.from({ length: 16 }, (_, i) => i), seed),
    })),
    groupIt: DAYS.map((day) => {
      const { puzzle, tiles } = groupItFor(day)
      return { day, index: groupItPuzzles.indexOf(puzzle as never), tiles }
    }),
    cues: [
      'Lead with the answer',
      'Income statement first: net income',
      'Close with the takeaway',
      'Then adjust for taxes',
      'Next, discount the cash flows',
      'Move on to the balance sheet',
      'Add that to the total',
      'Start by stating the formula:',
      'Answer first: it depends',
      'Finish it with a number',
      'Plain step',
      'Then: then: then',
      'Add',
    ].map((step) => ({ step, out: withoutCue(step) })),
    orderUp: ROLES.map((role) => ({
      role,
      days: DAYS.map((day) => ({
        day,
        rounds: orderUpFor(role, day, all).map((r) => ({
          number: r.question.number,
          framework: r.framework,
          steps: r.steps,
          shuffled: r.shuffled,
        })),
      })),
    })),
    calendar: {
      nows: NOWS.map(([y, m, d, h]) => {
        const now = new Date(y, m, d, h).getTime()
        return {
          now: [y, m, d, h],
          weekDays: weekDays(now),
          pastWeeks: pastWeeks(now),
          open: KEYS.map((key) => isOpen(key, now)),
        }
      }),
      keys: KEYS.map((key) => ({ key, dayNumber: dayNumber(key), weekOf: weekOf(key) })),
      text: ['2026-09-07', '2026-09-28', '2026-10-05', '2026-12-28'].map((monday) => {
        const week = weekOf(monday)
        return { monday, range: weekRange(week), long: longDate(week[2]), weekday: weekday(week[2]) }
      }),
    },
    results: [true, false].flatMap((solved) =>
      [0, 1, 2, 4].flatMap((mistakes) =>
        (['group-it', 'order-up'] as const).map((game) => ({
          game,
          solved,
          mistakes,
          line: resultLine(game, { solved, mistakes }),
          tag: resultTag(game, { solved, mistakes }),
        })),
      ),
    ),
  })
})
