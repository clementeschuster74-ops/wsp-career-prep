import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { cleanup, render, screen } from '@testing-library/react'
import { test, vi } from 'vitest'
import { PlacementTest } from '@/components/report/PlacementTest'
import { type Role } from '@/data/curriculum'
import { selectTest } from '@/data/placement'
import { buildPlan, planRequest } from '@/data/plan'
import { backupText, currentProgress, recordDrill, resetProgress, savePlacement } from '@/data/progress'
import { chapterOf, questionById } from '@/data/questionIndex'
import { setGoals, type Goals } from '@/lib/goals'
import { setRole } from '@/lib/role'

// Real output of src/components/report/PlacementTest.tsx for the native parity test
// (Apple/Tests/PlacementTestViewTests.swift): what the start page, the runner and the results say
// for real students (a fresh one, interview dates near and far, a test of another role, a test
// part answered with a topic stopped early, finished tests with and without a plan), next to each
// student's backup and goals so the native side reads the same state. Rendered in UTC on
// Thursday 2026-10-15 at midday. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/placement-test.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data, null, 1) + '\n')

const DAY = 86_400_000
const MADE = Date.UTC(2026, 9, 15, 12)
const IB: Role = 'Investment Banking'
const day = (offset: number) => new Date(MADE + offset * DAY).toISOString().slice(0, 10)
const goalsWith = (interviewDate: string | null): Goals => ({ interviewDate, bank: '', weeklyGoal: 20 })
const text = (el: Element | null | undefined) => el?.textContent ?? null

function setup(role: Role, goals: Goals, path: string) {
  cleanup()
  localStorage.clear()
  setRole(role)
  setGoals(goals)
  window.history.replaceState(null, '', path)
}

// The test's answers: each topic's first two wrong for the topic asked first (it stops early), the
// rest ready, almost and needs work in turn, for the first `answered` questions.
function answer(items: string[], answered: number) {
  const first = items.slice(0, answered)
  const stoppedTopic = chapterOf(questionById(items[0])!)
  let n = 0
  for (const id of first) {
    const x = questionById(id)!
    const inStopped = chapterOf(x) === stoppedTopic
    const verdict = inStopped ? 'needs-work' : (['ready', 'almost', 'needs-work'] as const)[n++ % 3]
    const kept = (x.keyPoints ?? []).filter((p) => !/^Watch out:\s*/i.test(p))
    recordDrill(
      id,
      {
        verdict,
        points: kept.map(() => (verdict === 'ready' ? 'hit' : verdict === 'almost' ? 'partial' : 'missed')),
      },
      x.q,
    )
  }
}

function capture(label: string, role: Role, goals: Goals) {
  render(<PlacementTest />)
  const h1 = text(screen.getByRole('heading', { level: 1 }))
  const base = { label, role, goals, backup: backupText(), heading: h1 }
  if (h1 === 'Placement test' && document.querySelector('dl')) {
    return {
      ...base,
      screen: 'start',
      intro: text(document.querySelector('h1 + p')),
      facts: [...document.querySelectorAll('dl > div')].map((d) => ({
        title: text(d.querySelector('dt')),
        detail: text(d.querySelector('dd')),
      })),
      start: text(screen.getByRole('button', { name: /^Start/ })),
      note: text(document.querySelector('dl ~ div p')),
    }
  }
  if (h1 === 'Placement test') {
    const form = document.querySelector('form')!
    return {
      ...base,
      screen: 'runner',
      line: text(document.querySelector('h1 + div p')),
      meta: text(form.querySelector('p')),
      timer: text(form.querySelectorAll('p')[1]),
      question: text(form.querySelector('h2')),
      footer: text([...document.querySelectorAll('p')].at(-1)),
    }
  }
  const card = document.querySelector('h1 + p + div')!
  return {
    ...base,
    screen: 'results',
    meta: text(document.querySelector('h1 + p')),
    summary: text(card.querySelector('p')),
    status: text(screen.getByRole('status')),
    action: text(card.querySelector('button')),
    topics: [...document.querySelectorAll('h2 + ul > li')].map((li) => {
      const spans = li.querySelectorAll(':scope > span')
      const name = spans[0]
      return {
        topic: name.firstChild?.textContent ?? null,
        note: text(name.querySelector('span')),
        counts: text(spans[spans.length - 1]),
      }
    }),
    answers: [...document.querySelectorAll('details li button')].map((b) => {
      const spans = b.querySelectorAll(':scope > span')
      return { number: text(spans[0]), q: text(spans[1]), label: text(spans[2]) }
    }),
  }
}

test('placement test goldens', async () => {
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.setSystemTime(MADE)
  // No gateway: the plan is the rules plan, as with no gateway natively.
  vi.stubGlobal('fetch', () => Promise.reject(new Error('offline')))
  const cases = []
  const items = selectTest(IB, {})

  // Start: a fresh student, with no date, a date tomorrow and one 30 days out.
  for (const [label, date] of [
    ['fresh', null],
    ['tomorrow', day(1)],
    ['today', day(0)],
    ['month', day(30)],
    ['past', day(-3)],
  ] as const) {
    resetProgress()
    setup(IB, goalsWith(date), '/progress/test')
    cases.push(capture(`start-${label}`, IB, goalsWith(date)))
  }

  // Runner: part answered, with the first topic stopped early.
  resetProgress()
  savePlacement(() => ({ role: IB, items, startedAt: MADE - 1000, byRules: 0 }))
  answer(items, 14)
  setup(IB, goalsWith(day(30)), '/progress/test')
  cases.push(capture('runner-part', IB, goalsWith(day(30))))

  // Runner: nothing answered yet.
  resetProgress()
  savePlacement(() => ({ role: IB, items, startedAt: MADE - 1000, byRules: 0 }))
  setup(IB, goalsWith(null), '/progress/test')
  cases.push(capture('runner-new', IB, goalsWith(null)))

  // Finished tests: by AI and with key terms, with no date, a date ahead and no plan, a plan, a
  // past date.
  const finished = (byRules: number) => {
    resetProgress()
    savePlacement(() => ({ role: IB, items, startedAt: MADE - 1000, byRules }))
    answer(items, 24)
    savePlacement((t) => ({ ...t!, finishedAt: MADE }))
  }
  finished(0)
  setup(IB, goalsWith(null), '/progress/test')
  cases.push(capture('results-no-date', IB, goalsWith(null)))

  finished(3)
  setup(IB, goalsWith(day(30)), '/progress/test')
  cases.push(capture('results-no-plan', IB, goalsWith(day(30))))

  finished(1)
  await buildPlan(planRequest(IB, { interviewDate: day(30), bank: '', weeklyGoal: 20 }, currentProgress()))
  setup(IB, goalsWith(day(30)), '/progress/test')
  cases.push(capture('results-plan', IB, goalsWith(day(30))))

  finished(0)
  setup(IB, goalsWith(day(-2)), '/progress/test')
  cases.push(capture('results-past', IB, goalsWith(day(-2))))

  // Starting again (?new) over a finished test, and another role's test (the role starts fresh).
  setup(IB, goalsWith(day(30)), '/progress/test?new')
  cases.push(capture('start-again', IB, goalsWith(day(30))))
  setup('Private Equity', goalsWith(day(30)), '/progress/test')
  cases.push(capture('start-other-role', 'Private Equity', goalsWith(day(30))))

  cleanup()
  vi.unstubAllGlobals()
  vi.useRealTimers()
  out('placement-test.json', { made: MADE, cases })
})
