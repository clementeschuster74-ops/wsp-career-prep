import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { act, cleanup, render, screen, within } from '@testing-library/react'
import { test, vi } from 'vitest'
import { Home } from '@/components/home/Home'
import { CHAPTERS, type Role } from '@/data/curriculum'
import { loadDemoProgress } from '@/data/demo'
import { backupText, resetProgress, restoreBackup } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { setLearner } from '@/lib/learner'
import { setRole } from '@/lib/role'

// Real output of src/components/home/Home.tsx (Home, the landing page; it replaced the Progress
// page, ReportCard.tsx) for the native parity test (Apple/Tests/HomeViewTests.swift): the greeting,
// Up next (rule-based with no AI, and the AI's pick with its reason), the practice streak, the four
// counts, Your level (level, ladder fills, stages done, the goal line), the path strip, Weak spots,
// Mock interviews and every By topic row. Each scenario carries its progress as a backup, which the
// Swift test reads back. Rendered in UTC with the AI unreachable unless the scenario says so. Never
// edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/home.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

// Thursday 2026-10-15, midday UTC.
const MADE = Date.UTC(2026, 9, 15, 12)

const text = (el: Element | null | undefined) => el?.textContent ?? null

const region = (name: string) => within(screen.getByRole('region', { name }))

async function capture(label: string, role: Role, name: string, load: () => void) {
  vi.setSystemTime(MADE)
  window.history.replaceState(null, '', '/home')
  resetProgress()
  setRole(role)
  setLearner({ name, declined: name === '' })
  load()
  const backup = backupText()
  render(<Home />)
  await act(async () => {
    await new Promise((r) => setTimeout(r, 50))
  })

  const h1 = screen.getByRole('heading', { level: 1 })
  const upNext = screen.getByRole('region', { name: 'Up next' })
  // The streak is the bar's flame; its details open in a dialog.
  await act(async () => {
    screen.getByRole('button', { name: /^Practice streak, / }).click()
  })
  const streak = screen.getByRole('dialog', { name: 'Practice streak' })
  const level = screen.getByRole('region', { name: 'Your level' })
  const ladder = within(level)
    .getAllByRole('listitem')
    .map((li) => ({
      label: text(li.querySelector(':scope > span:last-child')),
      current: li.getAttribute('aria-current') === 'step',
      width: (li.querySelector('.meter-fill') as HTMLElement).style.width,
    }))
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
  const rows = (panel: string) =>
    [...screen.getByRole('region', { name: panel }).querySelectorAll('li')].map(text)
  const result = {
    label,
    role,
    name,
    backup,
    greeting: text(h1),
    interviewLine: text(h1.nextElementSibling),
    upNext: {
      button: upNext.querySelector('button')!.getAttribute('aria-label'),
      texts: [...upNext.querySelectorAll('button > span')].map(text),
    },
    streak: {
      count: text(streak.querySelector('p span:nth-of-type(1)')),
      best: text(streak.querySelector('h2 + span')),
      days: within(streak).getAllByRole('listitem').map((li) => li.getAttribute('aria-label')),
      nudge: text(streak.querySelector(':scope > div > button')),
    },
    stats: [...screen.getByRole('region', { name: 'Statistics' }).querySelectorAll('button')].map(text),
    level: text(level.querySelector('p')),
    ladder,
    stagesDone: text([...level.querySelectorAll('p')].find((p) => / stages done\./.test(p.textContent ?? ''))),
    goal: text([...level.querySelectorAll('p')].find((p) => p.textContent?.startsWith('Goal:'))),
    path: region('Your path').getAllByRole('button').slice(1).map((b) => b.getAttribute('aria-label')),
    weakSpots: rows('Weak spots'),
    mockInterviews: rows('Mock interviews'),
    topics,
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

test('home goldens', async () => {
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.stubGlobal('fetch', vi.fn(async () => ({ ok: false })))
  const scenarios = [
    await capture('empty', 'Investment Banking', '', () => {}),
    await capture('demo', 'Investment Banking', 'Mary Ann Lee', () => loadDemoProgress('Investment Banking')),
    await capture('demo private equity', 'Private Equity', 'Ana', () => loadDemoProgress('Private Equity')),
    await capture('demo restructuring', 'Restructuring', 'Ana', () => loadDemoProgress('Restructuring')),
    await capture('full', 'Investment Banking', 'Mary', full),
    await capture('full hedge fund', 'Hedge Fund / Equity Research', 'Mary', full),
  ]
  vi.useRealTimers()
  vi.unstubAllGlobals()

  // The AI's pick among the stage's items (Home.test.tsx's second case): a fresh student, the AI
  // naming the second candidate it was offered.
  resetProgress()
  setRole('Investment Banking')
  window.history.replaceState(null, '', '/home')
  const reason = 'Your resume walk is the one you skip.'
  vi.stubGlobal(
    'fetch',
    vi.fn(async (_: string, init?: { body?: string }) => ({
      ok: true,
      json: async () => ({ id: JSON.parse(init?.body ?? '{}').candidates?.[1]?.id, reason }),
    })),
  )
  render(<Home />)
  const panel = screen.getByRole('region', { name: 'Up next' })
  await vi.waitFor(() => within(panel).getByText(/Picked by AI/), { timeout: 3000 })
  const ai = {
    reason,
    button: panel.querySelector('button')!.getAttribute('aria-label'),
    texts: [...panel.querySelectorAll('button > span')].map(text),
  }
  cleanup()
  vi.unstubAllGlobals()

  out('home.json', { timeZone: 'UTC', made: MADE, scenarios, ai })
}, 60_000)
