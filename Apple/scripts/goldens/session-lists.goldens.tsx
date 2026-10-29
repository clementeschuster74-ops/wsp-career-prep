import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { act, cleanup, fireEvent, render } from '@testing-library/react'
import { test, vi } from 'vitest'
import { CHAPTERS, CURRICULA, ROLES } from '@/data/curriculum'
import {
  replaceProgress,
  type Conversation,
  type MockInterview,
  type useProgress,
} from '@/data/progress'
import { syllabusFor } from '@/data/syllabus'
import { setRole } from '@/lib/role'
import { JumpBackIn, SessionsOverview } from '@/components/coach/SessionLists'

// Real output of src/components/coach/SessionLists.tsx for the native parity test
// (Apple/Tests/SessionListsTests.swift): what the AI Coach start screen's list (JumpBackIn) shows
// for Study and Mock interview, with and without a Study search, and what the study library's
// overview (SessionsOverview) shows, before and after Show all, for real roles and progress states
// built from the bundled curriculum and focus.json's real drill histories: titles, See all and
// where it goes, each row's icon, title, time, what it says to screen readers and what it opens. Written once per time
// zone, since "Today" / "Oct 6" are local days. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/session-lists.vitest.config.ts
type Progress = ReturnType<typeof useProgress>

const calls = vi.hoisted(() => ({ list: [] as string[][] }))
vi.mock('@/lib/coachMode', async (original) => ({
  ...(await original<typeof import('@/lib/coachMode')>()),
  goTo: (path: string) => calls.list.push(['goTo', path]),
  openMockSetup: (start?: string) => calls.list.push(['mockSetup', start ?? '']),
}))

const here = (name: string) => fileURLToPath(new URL(name, import.meta.url))
const out = (name: string, data: unknown) => writeFileSync(here(name), JSON.stringify(data) + '\n')

// wave1.goldens.ts's zones: the Swift test compares its own.
const ZONES = [
  'UTC',
  'GMT',
  'America/New_York',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
  'America/Santiago',
  'America/Sao_Paulo',
  'Europe/London',
  'Europe/Madrid',
  'Europe/Berlin',
  'Asia/Kolkata',
  'Asia/Kathmandu',
  'Asia/Shanghai',
  'Asia/Tokyo',
  'Australia/Sydney',
  'Pacific/Auckland',
]
const NOW = Date.UTC(2026, 9, 15, 15, 30)
const DAY = 86_400_000
const empty = (): Progress => ({
  starred: {},
  tags: {},
  drills: {},
  focus: {},
  sessions: {},
  conversations: {},
  mocks: {},
  notes: {},
  mine: {},
  sets: {},
  log: [],
})
const convo = (
  id: string,
  lessonId: string,
  updatedAt: number,
  current: string | null,
): Conversation => ({
  id,
  lessonId,
  startedAt: updatedAt - 1000,
  updatedAt,
  origin: { kind: 'session' },
  messages: [{ from: 'coach', text: 'x' }],
  current,
  covered: [],
})
const mock = (
  id: string,
  role: string,
  length: string,
  difficulty: string,
  updatedAt: number,
  done: boolean,
  scores: number[],
): MockInterview => ({
  id,
  role,
  setup: { mix: 'full', topics: [], source: 'all', difficulty, length },
  startedAt: updatedAt - 3_600_000,
  updatedAt,
  done,
  target: 'medium',
  rounds: [
    {
      turns: [{ from: 'coach', text: 'x' }],
      answers: scores.map((score, i) => ({
        number: `ACC-${i + 1}`,
        asked: `Question ${i + 1}`,
        score,
        takeaway: 'x',
      })),
    },
  ],
})

const LESSONS = CHAPTERS.flatMap((c) => CURRICULA[c].flatMap((s) => s.lessons))
const [IB, OTHER] = [ROLES[0], ROLES[1]]

const scenarios = (): Record<string, Progress> => {
  const focus = JSON.parse(readFileSync(here('focus.json'), 'utf8')) as {
    scenarios: Pick<Progress, 'drills' | 'sessions'>[]
  }
  const ids = (i: number) => syllabusFor(LESSONS[i].id).map((x) => x.id)
  const understood = (list: string[], at: number) =>
    Object.fromEntries(list.map((id, k) => [id, { status: 'understood' as const, at: at + k }]))

  // Real drill histories: weak spots for For you, low scores and stars for Mock's suggestions.
  const drilled = {
    ...empty(),
    drills: focus.scenarios[0].drills,
    sessions: focus.scenarios[0].sessions,
  }
  for (const id of Object.keys(drilled.drills).slice(0, 3)) drilled.starred[id] = true

  // More in progress than the lists show, study and mock, and finished ones of both.
  const busy = { ...empty(), drills: focus.scenarios[4].drills }
  for (const [k, i] of [3, 9, 17, 25, 33].entries()) {
    busy.conversations[`c${k}`] = convo(
      `c${k}`,
      LESSONS[i].id,
      NOW - k * DAY - 1000,
      ids(i)[1] ?? null,
    )
  }
  busy.sessions[LESSONS[9].id] = understood(ids(9).slice(0, 2), NOW - 3 * DAY)
  busy.sessions[LESSONS[40].id] = understood(ids(40), NOW - 1000)
  busy.sessions[LESSONS[48].id] = understood(ids(48), NOW - 9 * DAY)
  busy.mocks.m1 = mock('m1', IB, 'quick', 'standard', NOW - 2 * DAY + 500, false, [7, 6])
  busy.mocks.m2 = mock('m2', IB, 'superday', 'advanced', NOW - 40 * DAY, false, [])
  busy.mocks.m3 = mock('m3', IB, 'interview', 'adaptive', NOW - DAY, true, [8, 6.5, 9])
  busy.mocks.m4 = mock('m4', OTHER, 'quick', 'standard', NOW - 600, false, [5])
  for (const id of Object.keys(busy.drills).slice(0, 12)) busy.starred[id] = true

  return { empty: empty(), drilled, busy }
}

type Row = {
  icon: string
  title: string
  time: string | null
  hidden: string | null
  opens: string[]
}

// A row's Lucide icon by its class: a study session, a mock, a weak spot's lesson, a new one.
const iconOf = (el: Element) => {
  const c = el.querySelector('svg')?.getAttribute('class') ?? ''
  return c.includes('book-open')
    ? 'study'
    : c.includes('users-round')
      ? 'mock'
      : c.includes('target')
        ? 'target'
        : c.includes('compass')
          ? 'compass'
          : c
}
const click = (el: Element) => {
  calls.list.length = 0
  fireEvent.click(el)
  return calls.list[0] ?? []
}
const settle = () =>
  act(async () => {
    await import('@/data/focus')
    await new Promise((r) => setTimeout(r, 0))
  })
// The text a node shows, without what it says to screen readers only.
const shown = (el: Element) =>
  [...el.childNodes]
    .filter((n) => !(n instanceof Element && n.classList.contains('sr-only')))
    .map((n) => n.textContent)
    .join('')

async function jumpBackIn(type: 'study' | 'mock', query: string) {
  const { container } = render(
    <JumpBackIn type={type} query={query} onOpenLesson={(id) => calls.list.push(['lesson', id])} />,
  )
  await settle()
  const section = container.querySelector('section')
  if (!section) {
    cleanup()
    return null
  }
  const link = section.querySelector('button.coach-see-all')
  const rows: Row[] = [...section.querySelectorAll('button.coach-action')].map((b) => ({
    icon: iconOf(b),
    title: b.querySelector('.min-w-0 > span.block')!.textContent!,
    time: b.querySelector('.coach-action-meta')?.textContent ?? null,
    hidden: b.querySelector('.sr-only')?.textContent?.replace(/^, /, '') ?? null,
    opens: click(b),
  }))
  const result = {
    title: section.querySelector('h2')!.textContent!,
    hideTitle: section.querySelector('h2')!.classList.contains('sr-only'),
    seeAll: link ? { text: link.textContent!, opens: click(link) } : null,
    rows,
  }
  cleanup()
  return result
}

function readOverview(container: HTMLElement) {
  return [...container.querySelectorAll('section')].map((s) => {
    const toggle = s.querySelector('button.coach-start-link')
    return {
      title: s.querySelector('h2')!.textContent!,
      inProgress: [...s.querySelectorAll('button.study-row')].map((b) => {
        const spans = b.querySelectorAll('.min-w-0 > span')
        return {
          icon: iconOf(b),
          spokenKind: spans[0].querySelector('.sr-only')!.textContent!,
          title: shown(spans[0]),
          next: spans[1].textContent!,
          progress: b.querySelector('.study-row-meter > .sr-only')!.textContent!,
          width: (b.querySelector('.study-meter > span') as HTMLElement).style.width,
          when: b.querySelector('.study-row-when')!.textContent!,
          opens: click(b),
        }
      }),
      toggle: toggle
        ? { text: toggle.textContent!, expanded: toggle.getAttribute('aria-expanded') }
        : null,
      cards: [...s.querySelectorAll('button.study-card')].map((b) => ({
        title: b.textContent!,
        opens: click(b),
      })),
      finished: [...s.querySelectorAll('button.study-done')].map((b) => {
        const meta = b.querySelector('.study-done-meta')!
        return {
          icon: iconOf(b),
          title: b.children[1].textContent!,
          shaky: meta.querySelector('.text-shaky')?.textContent ?? null,
          meta: meta.lastChild?.textContent ?? '',
          spoken: b.getAttribute('aria-label')!,
          opens: click(b),
        }
      }),
    }
  })
}

async function overview() {
  const { container } = render(
    <SessionsOverview onOpenLesson={(id) => calls.list.push(['lesson', id])} />,
  )
  await settle()
  const before = readOverview(container)
  const toggle = container.querySelector('button.coach-start-link')
  let after = null
  if (toggle) {
    fireEvent.click(toggle)
    after = readOverview(container)
  }
  cleanup()
  return { before, after }
}

test('session lists goldens', async () => {
  vi.useFakeTimers({ toFake: ['Date'] })
  const states = scenarios()
  const lists: Record<string, unknown[]> = {}
  for (const tz of ZONES) {
    process.env.TZ = tz
    vi.setSystemTime(NOW)
    const blocks = []
    for (const [name, progress] of Object.entries(states)) {
      for (const role of [IB, OTHER]) {
        replaceProgress(progress)
        setRole(role)
        blocks.push({
          name,
          role,
          study: await jumpBackIn('study', ''),
          mock: await jumpBackIn('mock', ''),
          // A query is ignored outside Study.
          mockQuery: await jumpBackIn('mock', 'accounting'),
          overview: await overview(),
        })
      }
    }
    lists[tz] = blocks
  }
  delete process.env.TZ
  // Study's search reads only the curriculum.
  replaceProgress(empty())
  setRole(IB)
  const searches = []
  for (const query of ['accounting', 'enterprise value', 'wacc', 'LBO', 'goodwill', 'zzzz']) {
    searches.push({ query, list: await jumpBackIn('study', query) })
  }
  vi.useRealTimers()
  out('session-lists.json', { now: NOW, states, lists, searches })
})
