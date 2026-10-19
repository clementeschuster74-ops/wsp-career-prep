import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { renderToStaticMarkup } from 'react-dom/server'
import { afterAll, test, vi } from 'vitest'
import { Bar, MockSummary } from '@/components/report/Dashboard'
import type { MockInterview, Progress } from '@/data/progress'

// Real output of src/components/report/Dashboard.tsx's MockSummary and Bar for the native parity
// test (Apple/Tests/DashboardTests.swift): the completed count, the latest mock's relative date
// (Today, Yesterday, N days ago, "Oct 6"), its title and average (one decimal or "—"), and the
// start or resume button, for real mock setups; and the meter's fill width. Times are noon UTC so
// the local day is the same anywhere from UTC-11 to UTC+11. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/dashboard.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data, null, 1) + '\n')

const DAY = 86_400_000
const NOW = Date.UTC(2026, 9, 15, 12)

type Spec = {
  id: string
  ago: number
  done: boolean
  mix: string
  topics: string[]
  length: string
  scores: number[][]
}
const mock = (s: Spec): MockInterview => ({
  id: s.id,
  role: 'Investment Banking',
  setup: { mix: s.mix, topics: s.topics, source: 'list', difficulty: 'adaptive', length: s.length },
  startedAt: NOW - s.ago * DAY - 3_600_000,
  updatedAt: NOW - s.ago * DAY,
  done: s.done,
  target: 'standard',
  rounds: s.scores.map((r) => ({
    turns: [],
    answers: r.map((score, i) => ({ number: `ACC-${i + 1}`, asked: 'Q', score, takeaway: 'T' })),
  })),
})

const S = (
  id: string,
  ago: number,
  done: boolean,
  scores: number[][] = [],
  mix = 'full',
  topics: string[] = [],
  length = 'interview',
): Spec => ({ id, ago, done, mix, topics, length, scores })

const cases: { name: string; mocks: Spec[] }[] = [
  { name: 'none', mocks: [] },
  { name: 'only ongoing', mocks: [S('a', 0, false, [[6]])] },
  { name: 'today', mocks: [S('a', 0, true, [[7, 8], [9]])] },
  { name: 'yesterday, no answers', mocks: [S('a', 1, true, [], 'technical', ['Accounting', 'Valuation'], 'quick')] },
  { name: 'tie 7.25', mocks: [S('a', 3, true, [[7, 7, 7, 8]], 'behavioral')] },
  { name: 'tie 6.75', mocks: [S('a', 6, true, [[6, 7, 7, 7]], 'full', [], 'superday')] },
  { name: 'a week ago', mocks: [S('a', 7, true, [[5.5]])] },
  { name: 'long ago', mocks: [S('a', 40, true, [[10, 3, 4]], 'technical', ['M&A'])] },
  {
    name: 'ongoing and finished',
    mocks: [S('new', 0, false, [[4]]), S('old', 2, true, [[8]]), S('older', 9, true, [[2]])],
  },
  { name: 'technical quick', mocks: [S('a', 5, true, [[1, 2]], 'technical', [], 'quick')] },
]

afterAll(() => vi.useRealTimers())

test('dashboard goldens', () => {
  vi.useFakeTimers()
  vi.setSystemTime(NOW)
  const summaries = cases.map(({ name, mocks }) => {
    const progress = {
      mocks: Object.fromEntries(mocks.map((s) => [s.id, mock(s)])),
    } as unknown as Progress
    const div = document.createElement('div')
    div.innerHTML = renderToStaticMarkup(<MockSummary progress={progress} />)
    const header = div.querySelector('section > div')!
    const card = div.querySelector('section > div + div')!
    const buttons = card.querySelectorAll('button')
    const latest = buttons.length > 1 ? buttons[0] : null
    const spans = latest ? [...latest.querySelectorAll(':scope > span')] : []
    return {
      name,
      mocks,
      completed: header.querySelector('span')?.textContent ?? null,
      latestLine: spans[0]?.textContent ?? null,
      title: spans[1]?.textContent ?? null,
      score: spans[2]?.querySelector('span')?.textContent ?? null,
      intro: latest ? null : (card.querySelector('p')?.textContent ?? null),
      button: buttons[buttons.length - 1].textContent,
    }
  })
  const bars = [0, 0.05, 0.333, 0.5, 0.995, 1, 1.4, -0.2, 7 / 20, 13 / 30].map((value) => {
    const div = document.createElement('div')
    div.innerHTML = renderToStaticMarkup(<Bar value={value} />)
    return { value, width: (div.querySelector('span > span') as HTMLElement).style.width }
  })
  out('dashboard.json', { now: NOW, day: DAY, summaries, bars })
})
