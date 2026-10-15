import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { test, vi } from 'vitest'
import { Practice } from '@/components/report/Practice'
import { activityByDay, practiceByTopic, practiceStats } from '@/data/activity'
import { loadDemoProgress } from '@/data/demo'
import { readBackup, backupText, resetProgress, useProgress } from '@/data/progress'

// Real output of src/components/report/Practice.tsx for the native parity test
// (Apple/Tests/PracticeViewTests.swift): for an empty student and for the reviewers' demo progress
// seen on the day it was made and days later, what every range and view shows (the figures, each
// topic's row, the empty copy) and the year grid (each day's accessible name, its shade, the month
// over each week), next to activity.ts's own figures, topics and days that fed them. Rendered in
// UTC. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/practice.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const DAY = 86_400_000
// Thursday 2026-10-15, midday UTC.
const MADE = Date.UTC(2026, 9, 15, 12)

function Page() {
  return <Practice progress={useProgress()} />
}

// The SHADES entry a square's background is.
const shadeOf = (bg: string) =>
  bg.includes('ink) 8%') ? 0 : bg.includes('55%') ? 1 : bg.includes('70%') ? 2 : bg.includes('85%') ? 3 : 4

function capture(label: string, demo: boolean, later: number) {
  vi.setSystemTime(MADE)
  resetProgress()
  if (demo) loadDemoProgress('Investment Banking')
  const now = MADE + later * DAY
  vi.setSystemTime(now)
  const p = readBackup(backupText()).progress
  const days = [...activityByDay(p)].map(([key, d]) => ({ key, ...d }))
  const ranges = []
  for (const range of [7, 30, null] as const) {
    window.history.replaceState(null, '')
    render(<Page />)
    const empty = !screen.queryByRole('tablist')
    if (!empty) {
      fireEvent.click(screen.getByRole('button', { name: range === null ? 'All time' : `${range} days` }))
    }
    const figures = [...document.querySelectorAll('dl > div')].map((d) => ({
      label: d.querySelector('dt')!.textContent,
      value: d.querySelector('dd')!.textContent,
    }))
    const cells = screen.getAllByRole('button').filter((b) => b.closest('[aria-label="Practice by day"]'))
    const grid = {
      labels: cells.map((b) => b.getAttribute('aria-label')),
      shades: cells.map((b) => shadeOf((b as HTMLElement).style.background)),
      months: [...document.querySelectorAll('[aria-label="Practice by day"] > div')].map(
        (w) => w.querySelector('span')!.textContent,
      ),
    }
    const emptyText = empty ? document.querySelector('section p')!.textContent : null
    let topics: unknown = null
    let topicsEmpty: string | null = null
    if (!empty) {
      fireEvent.click(screen.getByRole('tab', { name: 'Topics' }))
      const list = screen.queryByRole('list', { name: 'Practice by topic' })
      if (list)
        topics = [...list.querySelectorAll('li')].map((li) => {
          const spans = li.querySelectorAll('span')
          return { name: spans[0].textContent, detail: spans[1].textContent, percent: spans[2].textContent }
        })
      else topicsEmpty = screen.getByRole('tabpanel').textContent
    }
    ranges.push({
      range,
      stats: practiceStats(p, range, now),
      byTopic: practiceByTopic(p, range, now),
      emptyText,
      figures,
      topics,
      topicsEmpty,
      grid,
    })
    cleanup()
  }
  return { label, now, days, ranges }
}

test('practice goldens', () => {
  vi.useFakeTimers({ toFake: ['Date'] })
  const scenarios = [
    capture('empty', false, 0),
    capture('demo', true, 0),
    capture('demo 3 days later', true, 3),
    capture('demo 20 days later', true, 20),
    capture('demo 400 days later', true, 400),
  ]
  vi.useRealTimers()
  out('practice.json', { timeZone: 'UTC', scenarios })
}, 60_000)
