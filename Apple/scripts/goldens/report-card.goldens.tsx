import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { act, cleanup, render, screen, within } from '@testing-library/react'
import { test, vi } from 'vitest'
import { ReportCard } from '@/components/report/ReportCard'
import { CHAPTERS, type Role } from '@/data/curriculum'
import { loadDemoProgress } from '@/data/demo'
import { backupText, resetProgress, restoreBackup } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { setLearner } from '@/lib/learner'
import { setDepth, setRole, type Depth } from '@/lib/role'

// Real output of src/components/report/ReportCard.tsx (the Progress page) for the native parity
// test (Apple/Tests/ReportCardViewTests.swift): the greeting, Your level (level, ladder fills, the
// goal line, both gauges), Weak spots, every By topic row (level cell, counts, concepts understood,
// average, to-goal, the next step's label and accessible name, or Done) and the recommended next
// step, rule-based with no AI and the AI's pick with its reason. Each scenario carries its progress
// as a backup, which the Swift test reads back. Rendered in UTC with the AI unreachable unless the
// scenario says so. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/report-card.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

// Thursday 2026-10-15, midday UTC.
const MADE = Date.UTC(2026, 9, 15, 12)

const text = (el: Element | null | undefined) => el?.textContent ?? null

async function capture(label: string, role: Role, depth: Depth, name: string, load: () => void) {
  vi.setSystemTime(MADE)
  resetProgress()
  setRole(role)
  setDepth(depth)
  setLearner({ name, declined: name === '' })
  load()
  const backup = backupText()
  // Weak spots load the question data on demand; have it in before rendering.
  await import('@/data/focus')
  render(<ReportCard />)
  await act(async () => {
    await new Promise((r) => setTimeout(r, 50))
  })

  const h1 = screen.getByRole('heading', { level: 1 })
  const level = screen.getByRole('region', { name: 'Your level' })
  const ladder = within(level)
    .getAllByRole('listitem')
    .map((li) => ({
      label: text(li.querySelector(':scope > span:last-child')),
      current: li.getAttribute('aria-current') === 'step',
      width: (li.querySelector('.meter-fill') as HTMLElement).style.width,
    }))
  const gauges = [...level.querySelectorAll('dl > div')].map((d) => {
    const spans = d.querySelectorAll('dd > span')
    return { label: text(d.querySelector('dt')), value: text(spans[0]), detail: text(spans[2]) }
  })
  const weakPanel = screen.getByRole('region', { name: 'Weak spots' })
  const weak = {
    note: text(weakPanel.querySelector('p')),
    rows: [...weakPanel.querySelectorAll('li')].map((li) => text(li.querySelector('span'))),
  }
  const topicsPanel = screen.getByRole('region', { name: 'By topic' })
  const topics = [...topicsPanel.querySelectorAll('li')].map((li) => {
    const row = li.firstElementChild!
    const [name, levelCell, avg, goal, action] = [...row.children] as HTMLElement[]
    const blocks = levelCell.querySelectorAll(':scope > span.block')
    const button = action.querySelector('button')
    return {
      topic: text(name),
      level: text(levelCell.firstChild),
      count: text(blocks[0]),
      concepts: blocks[1] ? text(blocks[1].querySelector('[tabindex]')) : null,
      avg: avg.dataset.empty === undefined ? text(avg.lastChild) : null,
      goal: goal.dataset.empty === undefined ? text(goal.lastElementChild) : null,
      action: button ? { label: text(button), name: button.getAttribute('aria-label') } : null,
      done: button ? null : text(action),
    }
  })
  const next = within(screen.getByRole('region', { name: 'Recommended next step' }))
  const nextTexts = [...next.getByRole('button').parentElement!.querySelectorAll('p')].map(text)
  const result = {
    label,
    role,
    depth,
    name,
    backup,
    greeting: text(h1),
    subline: text(h1.nextElementSibling),
    level: text(level.querySelector('p')),
    ladder,
    goal: text([...level.querySelectorAll('p')].find((p) => p.textContent?.startsWith('Goal:'))),
    gauges,
    weak,
    topicsNote: text(topicsPanel.querySelector('p')),
    topics,
    next: { texts: nextTexts, button: text(next.getByRole('button')) },
  }
  cleanup()
  return result
}

// Every question on every topic scored 10, so every topic and the whole list reach the goal.
function full() {
  const file = JSON.parse(backupText())
  const all = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
  file.progress.drills = Object.fromEntries(
    all.map((x) => [
      x.id,
      { verdict: 'ready', at: MADE - 86_400_000, attempts: [{ at: MADE - 86_400_000, verdict: 'ready', points: Array(10).fill('hit') }] },
    ]),
  )
  restoreBackup(JSON.stringify(file))
}

test('report card goldens', async () => {
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.stubGlobal('fetch', vi.fn(async () => ({ ok: false })))
  const scenarios = [
    await capture('empty', 'Investment Banking', 'focused', '', () => {}),
    await capture('demo', 'Investment Banking', 'focused', 'Mary Ann Lee', () => loadDemoProgress('Investment Banking')),
    await capture('demo comprehensive', 'Investment Banking', 'comprehensive', 'Mary', () =>
      loadDemoProgress('Investment Banking'),
    ),
    await capture('demo private equity', 'Private Equity', 'focused', 'Ana', () => loadDemoProgress('Private Equity')),
    await capture('demo restructuring comprehensive', 'Restructuring', 'comprehensive', 'Ana', () =>
      loadDemoProgress('Restructuring'),
    ),
    await capture('full', 'Investment Banking', 'focused', 'Mary', full),
    await capture('full comprehensive', 'Hedge Fund / Equity Research', 'comprehensive', 'Mary', full),
  ]
  vi.useRealTimers()
  vi.unstubAllGlobals()

  // The AI's pick (ReportCard.test.tsx's second case): a fresh student, the AI naming the mock.
  resetProgress()
  setRole('Investment Banking')
  setDepth('focused')
  const reason = 'You haven’t tried a mock interview yet.'
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: true, json: async () => ({ id: 'mock:new', reason }) })),
  )
  render(<ReportCard />)
  const panel = within(screen.getByRole('region', { name: 'Recommended next step' }))
  const ruleTitle = text(panel.getByText(/^Practice /))
  await panel.findByText('Run a mock interview', {}, { timeout: 3000 })
  const ai = {
    pickId: 'mock:new',
    reason,
    ruleTitle,
    texts: [...panel.getByRole('button').parentElement!.querySelectorAll('p')].map(text),
    button: text(panel.getByRole('button')),
  }
  cleanup()
  vi.unstubAllGlobals()

  out('report-card.json', { timeZone: 'UTC', made: MADE, scenarios, ai })
}, 60_000)
