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

// Real output of src/components/home/Home.tsx (Home, the landing page) for the native parity test
// (Apple/Tests/HomeViewTests.swift): the greeting, Your next step, the practice streak with its
// freezes, the strip (the stage, the level and the four counts), Quick actions, the weekly goal,
// Achievements, Weak spots, Mock interviews and every By topic row. Each scenario carries its progress as a backup, which the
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
  const next = screen.getByRole('region', { name: 'Your next step' })
  const heroButton = next.querySelector('button')!
  // The streak is the bar's flame; its details open in a dialog.
  await act(async () => {
    screen.getByRole('button', { name: /^Practice streak, / }).click()
  })
  const streak = screen.getByRole('dialog', { name: 'Practice streak' })
  const strip = screen.getByRole('region', { name: 'Your stats at a glance' })
  const levelCell = strip.querySelector(':scope > div[aria-label]') as HTMLElement
  const topicsPanel = screen.getByRole('region', { name: 'By topic' })
  const topics = [...topicsPanel.querySelectorAll('li')].map((li) => {
    const row = li.firstElementChild!
    const [name, levelCell, avg, goal, action] = [...row.children] as HTMLElement[]
    // The level, then ", n of m practiced" for screen readers, then the dotted concepts link
    const practiced = levelCell.querySelector(':scope > .sr-only')
    const concepts = levelCell.querySelector(':scope > span.block [tabindex]')
    const button = action.querySelector('button')
    return {
      topic: text(name),
      level: text(levelCell.firstChild),
      count: practiced ? text(practiced) : null,
      concepts: concepts ? text(concepts) : null,
      avg: avg.dataset.empty === undefined ? text(avg.lastChild) : null,
      goal: goal.dataset.empty === undefined ? text(goal.lastElementChild) : null,
      action: button ? { label: text(button), name: button.getAttribute('aria-label') } : null,
      done: button ? null : text(action),
    }
  })
  const rows = (panel: string) =>
    [...screen.getByRole('region', { name: panel }).querySelectorAll('li')].map(text)
  const achievements = screen.getByRole('region', { name: 'Achievements' })
  const quick = screen.getByRole('region', { name: 'Quick actions' })
  const week = screen.getByRole('region', { name: 'Weekly goal' })
  const result = {
    label,
    role,
    name,
    backup,
    greeting: text(h1),
    hero: { name: heroButton.getAttribute('aria-label'), title: text(heroButton.querySelector('span')) },
    streak: {
      count: text(streak.querySelector('p span:nth-of-type(1)')),
      best: text(streak.querySelector('h2 + span')),
      days: within(streak).getAllByRole('listitem').map((li) => li.getAttribute('aria-label')),
      freezes: [...streak.querySelectorAll('p')].find((p) => /streak freeze/.test(p.textContent ?? ''))?.textContent ?? null,
      nudge: text(streak.querySelector(':scope > div > button')),
    },
    stats: [...strip.querySelectorAll(':scope > button')].map((b) => b.getAttribute('aria-label')),
    level: { name: levelCell.getAttribute('aria-label'), text: text(levelCell.lastElementChild) },
    quick: [...quick.querySelectorAll('li button')].map((b) =>
      [...b.querySelectorAll(':scope > span > span')].map(text),
    ),
    week: text(week.querySelector('p')),
    achievements: {
      count: text(achievements.querySelector('p')),
      shown: [...achievements.querySelectorAll('ul li')].map((li) => li.getAttribute('aria-label')),
      next: text(achievements.querySelector(':scope p.border-t, :scope div.border-t')),
    },
    weakSpots: [...screen.getByRole('region', { name: 'Weak spots' }).querySelectorAll('li button')].map((b) =>
      b.getAttribute('aria-label'),
    ),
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

  out('home.json', { timeZone: 'UTC', made: MADE, scenarios })
}, 60_000)
