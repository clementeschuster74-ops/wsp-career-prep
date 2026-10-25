import { writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { test } from 'vitest'
import { suggestionsFor } from '@/components/mock/suggestions'
import { MockCoordinator } from '@/components/mock/MockCoordinator'
import { CHAPTERS, ROLES, type Role } from '@/data/curriculum'
import type { PointResult, Verdict } from '@/data/drill'
import { conceptsOf } from '@/data/focus'
import { sourceQuestions } from '@/data/mock'
import {
  backupText,
  currentProgress,
  replaceProgress,
  resetProgress,
  type DrillRecord,
} from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { setRole } from '@/lib/role'

// Real behavior of src/components/mock/MockCoordinator.tsx for the native parity test
// (Apple/Tests/MockCoordinatorTests.swift): the setup conversation driven through its cards, Skip,
// Done, the composer's Adjust action and the coordinator's replies, for several roles and student
// records (each saved as the web's backup text, which the native store restores). After every step:
// the thread as shown, the open card, and the request sent to /api/interview; at the end, the
// interview saved by Start. Also every suggested interview's opening, per role and record. Never
// edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/mock-coordinator.vitest.config.ts

// Run from the repo root (the config's root); in jsdom import.meta.url isn't a file URL.
const OUT = join(process.cwd(), 'Apple/scripts/goldens/mock-coordinator.json')

// mulberry32, so the records are the same on every run.
const rng = (seed: number) => () => {
  seed = (seed + 0x6d2b79f5) | 0
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296
}
const bank = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])

// A record: none, or seeded drills (some mostly missed) and stars over the bank.
function record(seed: number) {
  resetProgress()
  if (seed === 0) return backupText()
  const drills: Record<string, DrillRecord> = {}
  const starred: Record<string, true> = {}
  const r = rng(seed)
  const pick = <T,>(xs: readonly T[]) => xs[Math.floor(r() * xs.length)]
  let clock = 1_700_000_000_000 + seed * 10_000_000
  const missRate = 0.2 + r() * 0.7
  for (let n = 0; n < 40 + Math.floor(r() * 300); n++) {
    const x = pick(bank)
    const points: PointResult[] = conceptsOf(x).map(() => {
      const v = r()
      return v < missRate ? 'missed' : v < missRate * 1.4 ? 'partial' : 'hit'
    })
    const verdict: Verdict = points.every((p) => p === 'hit') ? 'ready' : 'almost'
    const at = (clock += 1 + Math.floor(r() * 5000))
    drills[x.id] = { verdict, at, attempts: [{ at, verdict, points }] }
  }
  for (let n = 0; n < 1 + Math.floor(r() * 30); n++) starred[pick(bank).id] = true
  replaceProgress({ ...currentProgress(), drills, starred })
  return backupText()
}

type Reply = {
  role: string
  mix: string
  topics_changed: boolean
  topics: string[]
  difficulty: string
  length: string
  source: string
  all_of_list: boolean
  start: boolean
  reply: string
  note: string
}
const reply = (r: Partial<Reply>): Reply => ({
  role: 'unchanged',
  mix: 'unchanged',
  topics_changed: false,
  topics: [],
  difficulty: 'unchanged',
  length: 'unchanged',
  source: 'unchanged',
  all_of_list: false,
  start: false,
  reply: '',
  note: '',
  ...r,
})

type Action =
  | { pick: number }
  | { toggle: number }
  | { done: true }
  | { skip: true }
  | { adjust: true }
  | { say: string; reply: Reply | null }

type Scenario = {
  name: string
  role: Role
  seed: number
  start?: string
  message?: string
  // The coordinator's reply to the first message.
  first?: Reply | null
  actions: Action[]
}

const LBO = 'LBO / Sponsors'
const SCENARIOS: Scenario[] = [
  {
    name: 'cards, empty record',
    role: 'Investment Banking',
    seed: 0,
    actions: [
      { pick: 0 },
      { pick: 0 },
      { pick: 1 },
      { pick: 3 },
      { pick: 2 },
      { pick: 1 },
      { pick: 4 },
      { pick: 0 },
      { pick: 1 },
      { pick: 1 },
      { pick: 1 },
      { pick: 1 },
      { pick: 5 },
      { pick: 0 },
    ],
  },
  {
    name: 'topics, role and source, seeded record',
    role: 'Investment Banking',
    seed: 1,
    actions: [
      { pick: 3 },
      { toggle: 0 },
      { toggle: 2 },
      { toggle: 0 },
      { toggle: 4 },
      { done: true },
      { skip: true },
      { pick: 1 },
      { pick: 0 },
      { pick: 2 },
      { pick: 1 },
      { pick: 4 },
      { pick: 1 },
      { pick: 1 },
      { pick: 2 },
      { pick: 2 },
      { pick: 0 },
    ],
  },
  {
    name: 'skips, Private Equity',
    role: 'Private Equity',
    seed: 2,
    actions: [
      { skip: true },
      { skip: true },
      { pick: 1 },
      { pick: 3 },
      { skip: true },
      { pick: 1 },
      { pick: 4 },
      { skip: true },
      { pick: 1 },
      { pick: 0 },
      { skip: true },
      { adjust: true },
      { pick: 1 },
      { pick: 2 },
      { pick: 0 },
    ],
  },
  {
    name: 'behavioral then adjust from the composer',
    role: 'Restructuring',
    seed: 3,
    actions: [
      { pick: 2 },
      { adjust: true },
      { pick: 2 },
      { pick: 2 },
      { pick: 1 },
      { pick: 5 },
      { pick: 0 },
    ],
  },
  {
    name: 'own words',
    role: 'Investment Banking',
    seed: 1,
    actions: [
      {
        say: 'A technical LBO round, please',
        reply: reply({
          mix: 'technical',
          topics_changed: true,
          topics: [LBO, 'Valuation'],
          reply: 'Technical on LBOs.',
        }),
      },
      { say: 'Hmm', reply: null },
      // A topic the bank doesn't have: the reply fails its check, as no reply.
      {
        say: 'And astrology',
        reply: reply({ topics_changed: true, topics: ['Astrology'], reply: 'Sure.' }),
      },
      {
        say: 'Make it hard and short, from my starred list, all of it',
        reply: reply({
          difficulty: 'advanced',
          length: 'quick',
          source: 'starred',
          all_of_list: true,
          reply: 'Advanced and quick.',
          note: 'Starred questions it is.',
        }),
      },
      { pick: 1 },
      {
        say: 'Actually for Private Equity, from what needs work',
        reply: reply({ role: 'Private Equity', source: 'needs-work', reply: 'Switched.' }),
      },
      { pick: 1 },
      { pick: 4 },
      {
        say: 'Not tried yet please',
        reply: reply({ source: 'not-tried', reply: 'Untried ones.' }),
      },
      {
        say: 'Start',
        reply: reply({ start: true, reply: 'Starting.' }),
      },
    ],
  },
  {
    name: 'own words, behavioral drops topics; start when decided',
    role: 'Hedge Fund / Equity Research',
    seed: 0,
    actions: [
      {
        say: 'Behavioral',
        reply: reply({ mix: 'behavioral', reply: 'Behavioral it is.' }),
      },
      {
        say: 'Also valuation',
        reply: reply({ topics_changed: true, topics: ['Valuation'], reply: 'Noted.' }),
      },
      {
        say: 'Start, from my starred list',
        reply: reply({
          difficulty: 'standard',
          source: 'starred',
          start: true,
          reply: 'Ready.',
        }),
      },
      {
        say: 'Go ahead',
        reply: reply({ start: true, all_of_list: true, reply: 'Starting now.' }),
      },
    ],
  },
  {
    name: 'own words while asking topics',
    role: 'Corporate FP&A',
    seed: 4,
    actions: [
      { pick: 3 },
      {
        say: 'Full interview after all',
        reply: reply({ mix: 'full', reply: 'Full it is.' }),
      },
      {
        say: 'Start',
        reply: reply({ start: true, difficulty: 'adaptive', reply: 'Here we go.' }),
      },
    ],
  },
  {
    name: 'first message from the start screen',
    role: 'Sales & Trading',
    seed: 0,
    message: 'A quick technical round',
    first: reply({ mix: 'technical', length: 'quick', reply: 'Quick and technical.' }),
    actions: [{ pick: 0 }, { pick: 0 }],
  },
  {
    name: 'first message the coordinator cannot follow',
    role: 'Investment Banking',
    seed: 0,
    message: 'Blah',
    first: null,
    actions: [{ pick: 1 }],
  },
]

const settle = () =>
  act(async () => {
    for (let i = 0; i < 8; i++) await new Promise((r) => setTimeout(r, 0))
  })

// The thread as shown: the student's messages, answered questions and the coordinator's lines.
function thread() {
  const region = screen.getByRole('region', { name: 'Set up a mock interview' })
  return [...region.children].flatMap((node) => {
    const el = node as HTMLElement
    if (el.querySelector('[data-speaker="student"]'))
      return [{ student: el.querySelector('[data-speaker="student"]')!.textContent! }]
    if (el.classList.contains('rounded-xl')) {
      const [q, a] = el.querySelectorAll('p')
      return [{ question: q.textContent!, answer: a.textContent! }]
    }
    const lines = [...el.querySelectorAll('[data-speaker="coach"]')].map((p) => p.textContent!)
    return lines.length ? [{ coach: lines }] : []
  })
}

// The open question's card.
function card() {
  const dialog = screen.getByRole('dialog')
  const rows = [...dialog.querySelectorAll<HTMLButtonElement>('.divide-y > button')]
  const footer = [...dialog.querySelectorAll<HTMLButtonElement>('.divide-y > div button')]
  const action = footer.find((b) => b.textContent === 'Done' || b.textContent === 'Skip')
  return {
    title: dialog.getAttribute('aria-label'),
    options: rows.map((b) => {
      const [main, line] = b.querySelectorAll<HTMLElement>('span.min-w-0 > span.block')
      return {
        label: main.firstChild!.textContent,
        tag: main.querySelector('span')?.textContent ?? null,
        line: line?.textContent ?? null,
        disabled: b.disabled ? b.title : null,
        pressed: b.getAttribute('aria-pressed'),
      }
    }),
    footer: action ? `${action.textContent}${action.disabled ? ' (disabled)' : ''}` : null,
  }
}

const saved = () =>
  Object.values(currentProgress().mocks).map((m) => ({
    role: m.role,
    setup: m.setup,
    setupTurns: m.setupTurns,
  }))

test('mock coordinator goldens', async () => {
  const user = userEvent.setup()
  const queue: (Reply | null)[] = []
  let requests: unknown[] = []
  vi.stubGlobal('fetch', async (_url: unknown, init: { body: string }) => {
    requests.push(JSON.parse(init.body))
    const r = queue.shift()
    return r ? { ok: true, json: async () => r } : { ok: false }
  })

  const scenarios: unknown[] = []
  for (const s of SCENARIOS) {
    setRole(s.role)
    const backup = record(s.seed)
    window.history.replaceState(null, '', '/mock-interviews/new')
    queue.length = 0
    requests = []
    if (s.message !== undefined) queue.push(s.first ?? null)
    render(<MockCoordinator start={s.start ?? null} message={s.message} />)
    await settle()
    const steps = [{ thread: thread(), card: card(), requests }]
    for (const a of s.actions) {
      requests = []
      const dialog = () => screen.getByRole('dialog')
      const rows = () => [...dialog().querySelectorAll<HTMLButtonElement>('.divide-y > button')]
      if ('pick' in a || 'toggle' in a) {
        const row = rows()['pick' in a ? a.pick : a.toggle]
        if (!row || row.disabled)
          throw new Error(`${s.name}: no option ${JSON.stringify(a)} in ${JSON.stringify(card())}`)
        fireEvent.click(row)
      }
      else if ('done' in a)
        fireEvent.click([...dialog().querySelectorAll('button')].find((b) => b.textContent === 'Done')!)
      else if ('skip' in a)
        fireEvent.click([...dialog().querySelectorAll('button')].find((b) => b.textContent === 'Skip')!)
      else if ('adjust' in a) {
        fireEvent.click(screen.getAllByRole('button', { name: 'Coach actions' })[0])
        fireEvent.click(screen.getByRole('menuitem', { name: /Adjust interview setup/ }))
      } else {
        queue.push(a.reply)
        await user.type(
          screen.getByRole('textbox', { name: 'Message the coordinator' }),
          `${a.say}{Enter}`,
        )
      }
      await settle()
      const started = window.location.pathname !== '/mock-interviews/new'
      steps.push({ thread: thread(), card: started ? null : card(), requests })
      if (started) break
    }
    scenarios.push({
      name: s.name,
      role: s.role,
      backup,
      start: s.start ?? null,
      message: s.message ?? null,
      first: s.message !== undefined ? (s.first ?? null) : undefined,
      actions: s.actions,
      steps,
      saved: saved(),
    })
    cleanup()
  }

  // Every suggested interview's opening, and Start straight from it.
  const openings: unknown[] = []
  for (const role of ROLES)
    for (const seed of [0, 1, 2]) {
      setRole(role)
      const backup = record(seed)
      const lists = { drills: currentProgress().drills, starred: currentProgress().starred }
      const ids = suggestionsFor(
        role,
        (src) => sourceQuestions(src, role, lists).length,
        lists.drills,
      ).map((x) => x.id)
      for (const id of [...ids, 'not-a-suggestion']) {
        window.history.replaceState(null, '', '/mock-interviews/new')
        render(<MockCoordinator start={id} />)
        const first = { thread: thread(), card: card() }
        fireEvent.click([...screen.getByRole('dialog').querySelectorAll<HTMLButtonElement>('.divide-y > button')][0])
        openings.push({ role, backup, id, ...first, saved: id === 'not-a-suggestion' ? [] : saved() })
        cleanup()
        resetProgress()
        replaceProgress({ ...currentProgress(), ...lists })
      }
    }

  writeFileSync(
    OUT,
    JSON.stringify({ scenarios, openings }) + '\n',
  )
  vi.unstubAllGlobals()
}, 600_000)
