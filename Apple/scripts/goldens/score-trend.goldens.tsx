import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { test, vi } from 'vitest'
import { ScoreTrend } from '@/components/report/ScoreTrend'
import { scoreByWeek } from '@/data/activity'
import { loadDemoProgress } from '@/data/demo'
import { backupText, readBackup, resetProgress } from '@/data/progress'

// Real output of src/components/report/ScoreTrend.tsx for the native parity test
// (Apple/Tests/ScoreTrendViewTests.swift): for an empty student and for the reviewers' demo progress
// seen on the day it was made and 40 and 90 days later, the weeks scoreByWeek gave it, then what the
// card renders from them: the empty copy, each column's accessible name, bar height and stagger
// index, the axis labels, the live line, and where the arrow keys, Home and End move the selection
// (and a hover). Rendered in UTC. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/score-trend.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const DAY = 86_400_000
// Thursday 2026-10-15, midday UTC.
const MADE = Date.UTC(2026, 9, 15, 12)

const live = () => document.querySelector('[aria-live="polite"]')?.textContent ?? null

function capture(label: string, demo: boolean, later: number) {
  vi.setSystemTime(MADE)
  resetProgress()
  if (demo) loadDemoProgress('Investment Banking')
  const now = MADE + later * DAY
  vi.setSystemTime(now)
  const p = readBackup(backupText()).progress
  const weeks = scoreByWeek(p, 12, now)
  render(<ScoreTrend progress={p} />)
  const group = screen.queryByRole('group', { name: 'Average score by week' })
  const emptyText = group ? null : document.querySelector('section p')!.textContent
  const buttons = group ? [...group.querySelectorAll('button')] : []
  const columns = buttons.map((b) => {
    const bar = b.querySelector('span') as HTMLElement | null
    return {
      label: b.getAttribute('aria-label'),
      height: bar ? bar.style.height : null,
      stagger: bar ? Number(bar.style.getPropertyValue('--i')) : null,
    }
  })
  const axis = group
    ? [...group.nextElementSibling!.querySelectorAll('span')].map((s) => s.textContent)
    : []
  const initial = live()
  // Keys from the selected column, each recorded as the live line and the one tab stop.
  const keys = []
  if (group) {
    for (const key of ['ArrowLeft', 'ArrowLeft', 'Home', 'ArrowLeft', 'ArrowRight', 'End', 'ArrowRight', 'Tab']) {
      const from = buttons.findIndex((b) => b.tabIndex === 0)
      fireEvent.keyDown(buttons[from], { key })
      keys.push({ key, from, selected: buttons.findIndex((b) => b.tabIndex === 0), live: live() })
    }
  }
  let hover = null
  if (group) {
    fireEvent.mouseEnter(buttons[3])
    hover = { index: 3, live: live(), selected: buttons.findIndex((b) => b.tabIndex === 0) }
  }
  cleanup()
  return { label, now, weeks, emptyText, columns, axis, live: initial, keys, hover }
}

test('score trend goldens', () => {
  vi.useFakeTimers({ toFake: ['Date'] })
  const scenarios = [
    capture('empty', false, 0),
    capture('demo', true, 0),
    capture('demo 40 days later', true, 40),
    capture('demo 90 days later', true, 90),
  ]
  vi.useRealTimers()
  // toFixed(1) on the exact ties a weekly average can land on (odd quarters) and a few others.
  const fixed = [0, 2, 7.25, 7.75, 8.125, 6.65, 9.95, 10, 1 / 3, 23 / 3].map((x) => ({
    x,
    text: x.toFixed(1),
  }))
  out('score-trend.json', { timeZone: 'UTC', scenarios, fixed })
}, 60_000)
