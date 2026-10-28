import { render, screen, within } from '@testing-library/react'
import { afterEach, expect, test } from 'vitest'
import { loadDemoProgress } from '@/data/demo'
import {
  currentStage,
  STAGE_IDS,
  stageItems,
  stages,
  type Item,
  type Stage,
  type StageId,
} from '@/data/path'
import { resetProgress, type Progress } from '@/data/progress'
import { readiness } from '@/data/readiness'
import { PathMap } from './PathMap'

afterEach(() => resetProgress())

const IB = 'Investment Banking'

// The path as Path shows it, for the demo student (a few topics drilled, some of it Shaky)
function renderMap() {
  loadDemoProgress(IB)
  const p: Progress = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  const r = readiness(IB, p)
  const path = stages(r, p.drills)
  const items = Object.fromEntries(
    STAGE_IDS.map((id) => [id, stageItems(id, r, p.drills, {}, '/path')]),
  ) as Record<StageId, Item[]>
  render(<PathMap path={path} here={currentStage(path)} items={items} />)
  const by = Object.fromEntries(path.map((s) => [s.id, s])) as Record<StageId, Stage>
  return { by, items }
}

const banner = (id: StageId) => within(document.getElementById(id)!)

test('a banner is the stage’s name, its pass bar in a few words, and its count: no eyebrow, no "Done"', () => {
  const { by } = renderMap()
  const core = banner('core')
  expect(core.getByRole('heading', { level: 2, name: 'Core Technicals' })).toBeInTheDocument()
  expect(core.getByText('None left Shaky')).toBeInTheDocument()
  expect(banner('depth').getByText('Average near Nailed It')).toBeInTheDocument()
  expect(banner('mocks').getByText('Almost There or better')).toBeInTheDocument()
  // Your Story and Behavioral Stories say nothing past their name (their steps are the bar)
  expect(banner('story').queryByText(/behavioral questions every interview asks/)).toBeNull()
  expect(banner('stories').queryByText(/Nail your 4 stories/)).toBeNull()
  // The count is bare figures; its words, and the stage's number, are for screen readers
  expect(core.getByText(`${by.core.have}/${by.core.total}`)).toBeInTheDocument()
  expect(core.getByText(new RegExp(`^Stage 2: ${by.core.status}`))).toHaveClass('sr-only')
  expect(screen.queryByText(/^STAGE|^Stage \d ·/)).toBeNull()
  expect(screen.queryByText('Done')).toBeNull()
  // The stage you're on is still said
  expect(banner('story').getByRole('heading', { level: 2 })).toHaveTextContent(', you’re here')
})

test('a triangle and a number show only where some are Shaky', () => {
  const { by } = renderMap()
  // Core Technicals counts its Shaky questions; the demo student has some
  expect(by.core.shaky).toBeGreaterThan(0)
  expect(banner('core').getByText(String(by.core.shaky))).toBeInTheDocument()
  expect(banner('mocks').queryByText(/Shaky/)).toBeNull()
  expect(banner('mocks').queryByText('0')).toBeNull()
})

test('a step is named by its item on the map, and in full for screen readers', () => {
  renderMap()
  const core = within(screen.getByRole('list', { name: 'Core Technicals steps' }))
  const accounting = core.getByRole('button', { name: /^Core Accounting: / })
  expect(accounting).toHaveTextContent(/^Accounting$/)
})

test('a speech bubble is only Scott’s own question: a stage with no picture shows its icon alone', () => {
  const { items } = renderMap()
  expect(screen.getByText('What is EBITDA, and why is it so widely used?')).toBeInTheDocument()
  // The stories and mocks stages had a bubble repeating a step's name; now each name shows once
  for (const stage of ['stories', 'mocks'] as const) {
    const todo = items[stage].find((x) => !x.done)!
    expect(screen.getAllByText(todo.title)).toHaveLength(1)
  }
})
