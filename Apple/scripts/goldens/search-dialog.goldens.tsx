import { readFileSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { act, cleanup, fireEvent, render } from '@testing-library/react'
import { test, vi } from 'vitest'
import type { Chat } from '@/data/coachChats'
import { CURRICULA } from '@/data/curriculum'
import {
  currentProgress,
  replaceProgress,
  resetProgress,
  type Conversation,
  type MockInterview,
} from '@/data/progress'
import { syllabusFor } from '@/data/syllabus'
import { SearchDialog } from '@/components/search/SearchDialog'

// Real output of src/components/search/SearchDialog.tsx for the native parity test
// (Apple/Tests/SearchViewTests.swift): for real lessons, saved conversations, mock interviews and
// Coach chats, what the dialog lists for each query (groups, counts, rows with their icon, title,
// topic or role, date, snippet and highlighted parts), what each row opens, its empty states and
// announcement, and where the arrow keys, Home and End move. Time zone UTC, locale en-US.
// Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/search-dialog.vitest.config.ts
const coach = vi.hoisted(() => ({ chats: [] as Chat[] }))
vi.mock('@/data/coachChats', () => ({ useCoachChats: () => coach.chats }))

const FILE = resolve('Apple/scripts/goldens/search-dialog.json')
const DAY = 86_400_000
const NOW = Date.UTC(2026, 9, 15, 15, 0)

type Part = [text: string, mark: boolean]
const parts = (el: Element | null): Part[] | null =>
  el
    ? [...el.childNodes]
        .map((n): Part => [n.textContent ?? '', n.nodeName === 'MARK'])
        .filter(([t]) => t.length)
    : null
const kindOf = (svg: Element | null) => {
  const c = svg?.getAttribute('class') ?? ''
  return c.includes('book-open')
    ? 'study'
    : c.includes('messages-square')
      ? 'mock'
      : c.includes('message-square-text')
        ? 'chat'
        : c
}

test('search dialog goldens', () => {
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.setSystemTime(NOW)

  const acc = CURRICULA.Accounting.flatMap((s) => s.lessons)
  const val = CURRICULA.Valuation.flatMap((s) => s.lessons)
  const [a, b, c] = acc
  const d = val[0]
  const convo = (
    id: string,
    lessonId: string,
    updatedAt: number,
    texts: string[],
  ): Conversation => ({
    id,
    lessonId,
    startedAt: updatedAt - 1000,
    updatedAt,
    origin: { kind: 'session' },
    messages: texts.map((text, i) => ({ from: i % 2 ? 'student' : 'coach', text })),
    current: null,
    covered: [],
  })
  const mock = (
    id: string,
    updatedAt: number,
    setup: MockInterview['setup'],
    role: string,
    texts: string[][],
  ): MockInterview => ({
    id,
    role,
    setup,
    startedAt: updatedAt - 1000,
    updatedAt,
    done: id === 'm1',
    target: 'standard',
    rounds: texts.map((turns) => ({
      turns: turns.map((text, i) => ({ from: i % 2 ? 'student' : 'coach', text })),
      answers: [],
    })),
  })
  const conversations = {
    c1: convo('c1', a.id, NOW - 2 * 3_600_000, [
      'What does depreciation do to cash flow on the three statements?',
      'It is a non-cash expense, so it is added back. Goodwill is tested for impairment, not amortized.',
    ]),
    c2: convo('c2', a.id, NOW - DAY, [
      'Walk me through the three statements.',
      'Net income flows down to cash.',
    ]),
    c3: convo('c3', b.id, NOW - 3 * DAY, [
      'A long opening before the term we search for appears: deferred revenue is a liability (a.b (c).',
    ]),
    c4: convo('c4', d.id, NOW - 400 * DAY, ['DCF: unlevered free cash flow, then a terminal value.']),
  }
  const mocks = {
    m1: mock(
      'm1',
      NOW - 5 * 3_600_000,
      { mix: 'technical', topics: ['Valuation'], source: 'bank', difficulty: 'mixed', length: 'quick' },
      'Investment Banking',
      [['Walk me through a DCF.', 'You project unlevered free cash flow and discount it.']],
    ),
    m2: mock(
      'm2',
      NOW - 2 * DAY,
      { mix: 'full', topics: [], source: 'bank', difficulty: 'mixed', length: 'superday' },
      '',
      [
        ['Why banking?'],
        ['How does goodwill impairment hit the statements?', 'It reduces net income and assets.'],
      ],
    ),
  }
  const concept = syllabusFor(c.id)[0]?.id ?? 'concept'
  const sessions = { [c.id]: { [concept]: { status: 'shaky' as const, at: NOW - 6 * DAY } } }
  const chats: Chat[] = [
    { id: 't1', title: 'DCF basics and cash', at: NOW - 30 * 60_000, pinned: false },
    { id: 't2', title: 'LBO returns', at: NOW - DAY - 3_600_000, pinned: true },
    { id: 't3', title: 'Goodwill questions', at: NOW - 10 * DAY, pinned: false },
    { id: 't4', title: 'Superday prep (part 2)', at: NOW - 20 * DAY, pinned: true },
  ]

  const titleWord = c.title.split(/\s+/)[0].toLowerCase()
  const queries = [
    '',
    '   ',
    'depreciation',
    'goodwill impairment',
    'impairment goodwill',
    'GOODWILL',
    'cash',
    'dcf',
    titleWord,
    'a.b (c',
    'deferred',
    'zzzz nothing',
    ' three   statements ',
  ]

  const cases: unknown[] = []
  const run = (label: string, withData: boolean) => {
    act(() => resetProgress())
    if (withData) act(() => replaceProgress({ ...currentProgress(), conversations, mocks, sessions }))
    coach.chats = withData ? chats : []
    const opened: unknown[] = []
    const record =
      (kind: string) =>
      (...args: unknown[]) =>
        opened.push([kind, ...args])
    const view = render(
      <SearchDialog
        onOpenSession={record('session')}
        onOpenConversation={record('conversation')}
        onOpenMock={record('mock')}
        onOpenChat={record('chat')}
        onClose={record('close')}
      />,
    )
    const input = view.getByRole('combobox')
    const active = () => {
      const id = input.getAttribute('aria-activedescendant')
      return id ? Number(id.split('-option-')[1]) : null
    }
    for (const query of withData ? queries : ['', 'cash']) {
      fireEvent.change(input, { target: { value: query } })
      const list = document.querySelector('[role=listbox]')
      const groups = list
        ? [...list.querySelectorAll('[role=group]')].map((g) => {
            const header = g.firstElementChild!
            return {
              label: header.firstChild?.textContent ?? '',
              count: header.querySelector('span')?.textContent ?? null,
              rows: [...g.querySelectorAll('[role=option]')].map((row) => {
                const before = opened.length
                fireEvent.click(row)
                const spans = row.querySelectorAll(':scope > div > div > span')
                return {
                  kind: kindOf(row.querySelector('svg')),
                  title: parts(spans[0]),
                  meta:
                    [...spans].find((s) => s.className.includes('max-sm:hidden'))?.textContent ??
                    null,
                  date:
                    [...spans].find((s) => s.className.includes('whitespace-nowrap'))
                      ?.textContent ?? null,
                  snippet: parts(row.querySelector(':scope > div > p')),
                  selected: row.getAttribute('aria-selected') === 'true',
                  opens: opened.slice(before),
                }
              }),
            }
          })
        : []
      const empty = list
        ? null
        : [...document.querySelectorAll('.text-center p')].map((p) => p.textContent)
      const live = document.querySelector('[aria-live]')?.textContent ?? ''
      // Arrow keys, Home and End from the first row, then Enter on where they ended.
      const keys = ['ArrowUp', 'ArrowDown', 'ArrowDown', 'End', 'ArrowDown', 'Home', 'ArrowUp']
      const moves = keys.map((key) => {
        fireEvent.keyDown(input, { key })
        return active()
      })
      const before = opened.length
      fireEvent.keyDown(input, { key: 'Enter' })
      cases.push({
        label,
        query,
        groups,
        empty,
        live,
        keys,
        moves,
        enter: opened.slice(before),
      })
      // Typing again starts from the first row.
      fireEvent.change(input, { target: { value: query + ' ' } })
      fireEvent.change(input, { target: { value: query } })
    }
    view.unmount()
    cleanup()
  }
  run('history', true)
  run('nothing', false)

  act(() => resetProgress())
  act(() => replaceProgress({ ...currentProgress(), conversations, mocks, sessions }))
  const state = JSON.parse(JSON.stringify(currentProgress()))
  vi.useRealTimers()

  // Dates on their own: midnights in UTC, today, yesterday, this year, other years, the future.
  const stamps = [
    NOW,
    NOW - 15 * 3_600_000,
    NOW - 16 * 3_600_000,
    NOW - DAY,
    NOW - 2 * DAY,
    NOW - 9 * DAY,
    Date.UTC(2026, 0, 1, 0, 0),
    Date.UTC(2025, 11, 31, 23, 59),
    Date.UTC(2019, 5, 3, 12),
    NOW + DAY,
    NOW + 40 * DAY,
  ]

  writeFileSync(
    FILE,
    JSON.stringify({ now: NOW, state, chats, cases, stamps }) + '\n',
  )
})

// Each date's label, rendered by the dialog with one chat at that time.
test('search dialog date goldens', () => {
  const file = FILE
  const data = JSON.parse(readFileSync(file, 'utf8'))
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.setSystemTime(NOW)
  act(() => resetProgress())
  const dates = (data.stamps as number[]).map((at) => {
    coach.chats = [{ id: 'x', title: 'Dated', at, pinned: false }]
    const view = render(
      <SearchDialog
        onOpenSession={() => {}}
        onOpenConversation={() => {}}
        onOpenMock={() => {}}
        onOpenChat={() => {}}
        onClose={() => {}}
      />,
    )
    const text = view.container.ownerDocument
      .querySelector('[role=option] .whitespace-nowrap')
      ?.textContent
    view.unmount()
    cleanup()
    return { at, text: text ?? null }
  })
  vi.useRealTimers()
  writeFileSync(file, JSON.stringify({ ...data, dates }) + '\n')
})
