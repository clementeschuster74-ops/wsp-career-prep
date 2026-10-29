import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { act, cleanup, fireEvent, render } from '@testing-library/react'
import { test, vi } from 'vitest'
import { PlanLine } from '@/components/report/StudyPlan'
import { ROLES } from '@/data/curriculum'
import { conceptsOf } from '@/data/focus'
import { selectTest } from '@/data/placement'
import { buildPlan, planRequest, replan } from '@/data/plan'
import {
  backupText,
  currentProgress,
  recordDrill,
  recordSessionConcept,
  resetProgress,
  restoreBackup,
  savePlan,
  type DrillRecord,
  type Progress,
} from '@/data/progress'
import { questionById, questionByNumber } from '@/data/questions'
import { setGoals } from '@/lib/goals'
import { setRole } from '@/lib/role'

// Real output of src/components/report/StudyPlan.tsx for the native parity test
// (Apple/Tests/StudyPlanViewTests.swift): for each student, the plan line Progress's This week
// shows (or nothing), and, with /progress?plan, the plan dialog's title, details, summary, week
// rows, the current week's items (6, then all after Show N more) and its Show more label. Each case
// carries the student's progress as the web's backup, so the native test reads exactly what the
// web rendered from. Rendered in UTC, at midday. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/study-plan.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const DAY = 86_400_000
// Thursday 2026-10-15, midday UTC.
const MADE = Date.UTC(2026, 9, 15, 12)
const TODAY = '2026-10-15'
const addDays = (k: number) => new Date(MADE + k * DAY).toISOString().slice(0, 10)
const BACKUP = 'wsp-interview-prep-progress'
const restore = (p: Progress) =>
  restoreBackup(JSON.stringify({ kind: BACKUP, version: 1, progress: p }))

type Test = 'none' | 'other' | 'partial' | 'finished'

// The role's placement test: none, another role's, part answered, or finished. Every third answer
// is wrong with every point missed, so the plan has weak concepts and study sessions to place.
function seedTest(role: string, test: Test) {
  resetProgress()
  if (test === 'none') return
  const owner = test === 'other' ? ROLES.find((r) => r !== role)! : role
  const items = selectTest(owner, {})
  const startedAt = MADE - 2 * DAY
  const answered = test === 'partial' ? 7 : items.length
  const drills: Record<string, DrillRecord> = {}
  items.slice(0, answered).forEach((id, i) => {
    const verdict = i % 3 === 0 ? 'needs-work' : i % 3 === 1 ? 'almost' : 'ready'
    const points = conceptsOf(questionById(id)!).map(() =>
      verdict === 'needs-work' ? 'missed' : verdict === 'almost' ? 'partial' : 'hit',
    )
    const at = startedAt + (i + 1) * 60_000
    drills[id] = { verdict, at, attempts: [{ at, verdict, points } as never] }
  })
  const p = currentProgress()
  restore({
    ...p,
    drills,
    placement: {
      role: owner,
      items,
      startedAt,
      byRules: 0,
      ...(test === 'partial' ? {} : { finishedAt: startedAt + 3_600_000 }),
    },
  })
}

type Case = {
  label: string
  role: string
  interviewDate: string | null
  weeklyGoal: number
  now: number
  building: boolean
  backup: string
  line: string[] | null
  dialog: unknown
}

function capture(label: string, role: string, interviewDate: string | null, weeklyGoal: number, now: number, building: boolean): Case {
  vi.setSystemTime(now)
  window.history.replaceState(null, '', '/progress')
  const { container } = render(<PlanLine />)
  // The row (a button, or a plain row while the plan builds): each visible part of it, the
  // status or the week, and the cyan words of what pressing it does.
  const row = container.querySelector('div')?.firstElementChild?.cloneNode(true) as Element | undefined
  row?.querySelectorAll('.sr-only').forEach((e) => e.remove())
  const line = row ? [...row.children].filter((e) => e.tagName !== 'svg').map((e) => e.textContent!) : null
  cleanup()

  let dialog: unknown = null
  window.history.replaceState(null, '', '/progress?plan')
  render(<PlanLine />)
  const box = document.querySelector('dialog')
  if (box) {
    const items = () =>
      [...box.querySelectorAll('ol ul button')].map((b) => {
        const spans = [...b.querySelectorAll(':scope > span')].filter((s) => !s.getAttribute('aria-hidden'))
        const number = spans.find((s) => s.className.includes('w-[52px]'))
        const title = spans.at(-1)!
        return {
          number: number?.textContent ?? null,
          title: title.textContent,
          done: !!b.querySelector('.sr-only'),
        }
      })
    const more = () => [...box.querySelectorAll('button[aria-expanded]')].map((b) => b.textContent)[0] ?? null
    const weeks = [...box.querySelectorAll('ol > li')].map((li) => {
      const spans = li.querySelectorAll(':scope > div > span')
      return {
        label: spans[0].textContent,
        focus: spans[1].textContent,
        status: spans[2].textContent,
        current: spans[0].className.includes('font-semibold'),
      }
    })
    const first = items()
    const firstMore = more()
    const toggle = box.querySelector('button[aria-expanded]')
    let all = null
    let allMore = null
    if (toggle) {
      fireEvent.click(toggle)
      all = items()
      allMore = more()
    }
    dialog = {
      title: box.querySelector('h2')!.textContent,
      meta: box.querySelector('h2 + p')!.textContent,
      summary: box.querySelector('ol')!.previousElementSibling!.textContent,
      weeks,
      items: first,
      more: firstMore,
      allItems: all,
      allMore,
      footer: [...box.querySelectorAll('div:last-child > button')].map((b) => b.textContent),
    }
  }
  cleanup()
  return {
    label,
    role,
    interviewDate,
    weeklyGoal,
    now,
    building,
    backup: JSON.stringify(JSON.parse(backupText())),
    line,
    dialog,
  }
}

test('study plan goldens', async () => {
  vi.useFakeTimers({ toFake: ['Date'] })
  const cases: Case[] = []
  for (const role of ROLES.slice(0, 2)) {
    setRole(role)
    const goals = (interviewDate: string | null, weeklyGoal = 20) => {
      setGoals({ interviewDate, bank: '', weeklyGoal })
      return { interviewDate, bank: '', weeklyGoal }
    }
    const at = (label: string, g: { interviewDate: string | null; weeklyGoal: number }, now = MADE, building = false) =>
      cases.push(capture(`${role}: ${label}`, role, g.interviewDate, g.weeklyGoal, now, building))

    vi.setSystemTime(MADE)
    seedTest(role, 'finished')
    at('no interview date', goals(null))
    at('interview passed', goals(addDays(-1)))
    seedTest(role, 'none')
    at('no test', goals(addDays(40)))
    seedTest(role, 'other')
    at("another role's test", goals(addDays(40)))
    seedTest(role, 'partial')
    at('test part answered', goals(addDays(40)))
    seedTest(role, 'finished')
    at('test finished, no plan', goals(addDays(40)))

    // Building: the planner never answers, so the build is still running.
    vi.stubGlobal('fetch', () => new Promise(() => {}))
    act(() => replan(role, goals(addDays(40)), currentProgress()))
    at('building', goals(addDays(40)), MADE, true)
    vi.stubGlobal('fetch', async () => ({ ok: false }))
    act(() => replan(role, { interviewDate: null, bank: '', weeklyGoal: 20 }, currentProgress()))

    // The rules plan, as buildPlan saves it when the AI planner isn't there.
    for (const [ahead, goal] of [
      [40, 20],
      [3, 20],
      [80, 10],
      [26, 50],
    ] as const) {
      vi.setSystemTime(MADE)
      seedTest(role, 'finished')
      const g = goals(addDays(ahead), goal)
      await act(() => buildPlan(planRequest(role, { ...g, interviewDate: g.interviewDate! }, currentProgress(), TODAY)))
      at(`plan, ${ahead} days at ${goal}`, g)
      if (ahead !== 40) continue
      // Some of week 1 and week 2 done on day 8, then seen on day 9 (week 2).
      const plan = currentProgress().plan!
      vi.setSystemTime(MADE + 8 * DAY)
      for (const w of plan.weeks.slice(0, 2)) {
        for (const n of w.questions.slice(0, 2)) recordDrill(questionByNumber(n)!.id, { verdict: 'ready' })
        if (w.sessions[0]) recordSessionConcept(w.sessions[0], 'Any concept', 'understood')
      }
      at('plan, day 9, some done', g, MADE + 9 * DAY)
      at('plan, last day', g, MADE + ahead * DAY)
      // Planned by AI, and a plan for another date (which no longer applies).
      vi.setSystemTime(MADE)
      savePlan({ ...plan, by: 'ai' })
      at('plan by AI', g)
      at('plan for another date', goals(addDays(41)))
    }
  }
  vi.useRealTimers()
  out('study-plan.json', { timeZone: 'UTC', today: TODAY, cases })
})
