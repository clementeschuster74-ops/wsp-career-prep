import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, beforeEach, expect, test, vi } from 'vitest'
import { CHAPTER_SHORT, chaptersFor } from '@/data/curriculum'
import {
  DRILLS_URL,
  drillSetUrl,
  drillUrl,
  extraQuestions,
  orderedTopics,
  rareTopics,
  redoUrl,
  setQuestions,
} from '@/data/drillOrder'
import { recordDrill, resetProgress, toggleStar } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { QuestionBank } from './QuestionBank'

const IB = 'Investment Banking'
const here = () => window.location.pathname + window.location.search
const open = (url: string) => window.history.replaceState(null, '', url)
const bank = (onOpenLesson = vi.fn()) => render(<QuestionBank onOpenLesson={onOpenLesson} />)
const category = (name: string) => screen.getByRole('heading', { name }).closest('li')!
const shaky = (number: string) =>
  recordDrill(questionByNumber(number)!.id, {
    verdict: 'needs-work',
    points: ['missed', 'partial', 'missed'],
  })

beforeEach(() => {
  resetProgress()
  sessionStorage.clear()
})
afterEach(() => sessionStorage.clear())

test("Drills is where Questions opens: a row per category in the role's order, one action per set", async () => {
  const user = userEvent.setup()
  open('/questions')
  bank()
  expect(await screen.findByRole('tab', { name: 'Drills' })).toHaveAttribute(
    'aria-selected',
    'true',
  )
  const rows = within(screen.getByRole('list', { name: 'Categories' })).getAllByRole('heading', {
    level: 2,
  })
  // By short name, the full one on hover
  expect(rows.map((h) => h.textContent)).toEqual(chaptersFor(IB).map((c) => CHAPTER_SHORT[c]))
  expect(rows[1]).toHaveAttribute('title', chaptersFor(IB)[1])

  const core = setQuestions(IB, 'Accounting', 'always')
  const depth = setQuestions(IB, 'Accounting', 'usually')
  const accounting = within(category('Accounting'))
  expect(accounting.getByText(/^Core/).parentElement).toHaveTextContent(`Core 0 of ${core.length}`)
  expect(accounting.getByText(/^Depth/).parentElement).toHaveTextContent(
    `Depth 0 of ${depth.length}`,
  )
  // Nothing Shaky yet, so no Redo; a set with no questions for the role says so, with no action
  expect(screen.queryByRole('button', { name: /^Redo Shaky/ })).not.toBeInTheDocument()
  expect(within(category('Brainteasers')).getByText(`None for ${IB}`)).toBeInTheDocument()
  expect(
    within(category('Brainteasers')).queryByRole('button', { name: /Core/ }),
  ).not.toBeInTheDocument()

  // A set opens as a sealed drill at its first question, returning here
  await user.click(accounting.getByRole('button', { name: 'Start Core Accounting' }))
  expect(here()).toBe(
    drillSetUrl({ kind: 'core', topic: 'Accounting' }, core[0].number, DRILLS_URL),
  )
})

test('how far a set has come, and Redo Shaky once some are', async () => {
  const user = userEvent.setup()
  const core = setQuestions(IB, 'Accounting', 'always')
  shaky(core[1].number)
  open('/questions?list=drills')
  bank()
  const accounting = within(
    await screen.findByRole('heading', { name: 'Accounting' }).then(() => category('Accounting')),
  )
  expect(accounting.getByText(/^Core/).parentElement).toHaveTextContent(
    `Core 1 of ${core.length} · 1 Shaky`,
  )
  // The set picks up at the first question not drilled
  expect(accounting.getByRole('button', { name: 'Continue Core Accounting' })).toBeInTheDocument()
  expect(accounting.getByRole('button', { name: 'Start Depth Accounting' })).toBeInTheDocument()
  // Another category has none
  expect(within(category('Valuation')).queryByRole('button', { name: /^Redo/ })).toBeNull()
  await user.click(accounting.getByRole('button', { name: 'Redo Shaky Accounting' }))
  expect(here()).toBe(redoUrl('Accounting', core[1].number, DRILLS_URL))
})

test('a category opens to its topics: study, a menu of drills, and the rarely asked ones folded', async () => {
  const user = userEvent.setup()
  const onOpenLesson = vi.fn()
  open('/questions?list=drills')
  bank(onOpenLesson)
  const toggle = await screen.findAllByRole('button', { name: 'Study by topic' })
  expect(toggle[0]).toHaveAttribute('aria-expanded', 'false')
  expect(screen.queryByRole('region', { name: /^Study by topic:/ })).not.toBeInTheDocument()
  await user.click(toggle[0])
  // The open category is in the address, so Back from a drill returns to it open
  expect(here()).toBe('/questions?list=drills&topic=accounting')
  const topics = within(screen.getByRole('region', { name: 'Study by topic: Accounting' }))
  const [first] = orderedTopics(IB, 'Accounting')
  const row = within(topics.getByRole('heading', { name: first.lesson.title }).closest('li')!)
  expect(row.getByText('Concepts Understood')).toBeInTheDocument()
  await user.click(row.getByRole('button', { name: `Study ${first.lesson.title}` }))
  expect(onOpenLesson).toHaveBeenCalledWith(first.lesson.id)

  // Its own drill and extra practice sit behind one menu
  await user.click(row.getByRole('button', { name: `More for ${first.lesson.title}` }))
  const menu = within(screen.getByRole('menu', { name: `More for ${first.lesson.title}` }))
  expect(menu.getByRole('menuitem', { name: 'Extra Practice' })).toBeInTheDocument()
  await user.click(menu.getByRole('menuitem', { name: 'Drill These Questions' }))
  expect(here()).toBe(
    drillUrl(
      'Accounting',
      first.lesson.id,
      first.questions[0].number,
      '/questions?list=drills&topic=accounting',
    ),
  )
})

test('topics only rarely asked fold away, and drill the rarely asked questions', async () => {
  const user = userEvent.setup()
  const [rare] = rareTopics(IB, 'Accounting')
  expect(rare).toBeTruthy()
  open('/questions?list=drills&topic=accounting')
  bank()
  const fold = await screen.findByRole('button', {
    name: `Less common for ${IB} (${rareTopics(IB, 'Accounting').length})`,
  })
  expect(fold).toHaveAttribute('aria-expanded', 'false')
  expect(screen.queryByRole('heading', { name: rare.lesson.title })).not.toBeInTheDocument()
  await user.click(fold)
  const row = within(screen.getByRole('heading', { name: rare.lesson.title }).closest('li')!)
  await user.click(row.getByRole('button', { name: `More for ${rare.lesson.title}` }))
  // Nothing to add to it: its drill is the extra practice
  expect(screen.queryByRole('menuitem', { name: 'Extra Practice' })).not.toBeInTheDocument()
  await user.click(screen.getByRole('menuitem', { name: 'Drill These Questions' }))
  expect(here()).toContain(`set=extra%3Aaccounting%3A${rare.lesson.id}`)
  expect(extraQuestions(IB, 'Accounting', rare.lesson.id).length).toBeGreaterThan(0)
})

test('a sealed drill is its set alone, in the order it started in, whatever the address says', async () => {
  const user = userEvent.setup()
  const core = setQuestions(IB, 'Accounting', 'always')
  // Filters and the outside-role switch in the address are ignored
  open(
    `${drillSetUrl({ kind: 'core', topic: 'Accounting' }, core[0].number)}&difficulty=hard&outside=1`,
  )
  bank()
  expect(await screen.findByRole('button', { name: 'Back to Drills' })).toBeInTheDocument()
  expect(screen.getByText(`Core Accounting · 1 of ${core.length}`)).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: /^Filters/ })).not.toBeInTheDocument()
  expect(screen.queryByRole('button', { name: 'Contents' })).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Back' })).toBeDisabled()
  await user.click(screen.getByRole('button', { name: /^Next question:/ }))
  expect(here()).toContain(`/questions/${core[1].number}?`)
  expect(here()).toContain('set=core%3Aaccounting')
  expect(here()).toContain('from=%2Fquestions%3Flist%3Ddrills')
  expect(here()).not.toContain('drill=1')
  expect(screen.getByText(`Core Accounting · 2 of ${core.length}`)).toBeInTheDocument()
  // Back is to where it began, named
  await user.click(screen.getByRole('button', { name: 'Back to Drills' }))
  expect(here()).toBe('/questions?list=drills')
})

test('Redo Shaky keeps its questions as they were when it started; Finish sums up and returns', async () => {
  const user = userEvent.setup()
  const [a, b] = setQuestions(IB, 'Accounting', 'always')
  shaky(a.number)
  shaky(b.number)
  open(redoUrl('Accounting', a.number, '/home') + '&drill=1')
  bank()
  expect(await screen.findByText('Redo Shaky Accounting · 1 of 2')).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Back to Home' })).toBeInTheDocument()
  // Drilling the first again (it is no longer Shaky) does not take it out of the run
  recordDrill(questionByNumber(a.number)!.id, {
    verdict: 'ready',
    points: ['hit', 'hit', 'hit', 'hit', 'hit', 'hit', 'hit', 'hit', 'hit', 'hit'],
  })
  await user.click(await screen.findByRole('button', { name: /^Next question:/ }))
  expect(screen.getByText('Redo Shaky Accounting · 2 of 2')).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: /^Next question/ })).not.toBeInTheDocument()

  await user.click(screen.getByRole('button', { name: 'Finish' }))
  const summary = within(await screen.findByRole('dialog', { name: 'Redo Shaky Accounting' }))
  expect(summary.getByText('Drilled').nextSibling).toHaveTextContent('1 of 2')
  expect(summary.getByText('Nailed It').nextSibling).toHaveTextContent('1')
  expect(sessionStorage.length).toBe(1)
  await user.click(summary.getByRole('button', { name: 'Back to Home' }))
  expect(here()).toBe('/home')
  // The run is done with
  await waitFor(() => expect(sessionStorage.length).toBe(0))
})

test('Starred questions drill as a set from where they are listed', async () => {
  const user = userEvent.setup()
  const picks = ['ACC-3', 'ACC-1', 'VAL-2'].map((n) => questionByNumber(n)!)
  for (const x of picks) toggleStar(x.id)
  open('/questions?topic=accounting&starred=1')
  bank()
  await user.click(await screen.findByRole('button', { name: 'Drill Starred' }))
  // The role's topic order, then by number
  expect(here()).toContain('/questions/ACC-1?')
  expect(here()).toContain('set=starred')
  expect(screen.getByText('Starred Questions · 1 of 3')).toBeInTheDocument()
  // Back names where it was opened
  await user.click(screen.getByRole('button', { name: 'Back to All questions' }))
  expect(here()).toBe('/questions?topic=accounting&starred=1')
})

test('Brain Teasers is a tab: its page loads when opened, and where it is lives in the address', async () => {
  const user = userEvent.setup()
  open('/questions?list=teasers')
  bank()
  expect(await screen.findByRole('heading', { name: 'Brain Teasers' })).toBeInTheDocument()
  expect(screen.getByRole('tab', { name: 'Brain Teasers' })).toHaveAttribute(
    'aria-selected',
    'true',
  )
  await user.click(screen.getAllByRole('button', { name: /today/ })[0])
  expect(here()).toMatch(
    /^\/questions\?list=teasers&game=(group-it|order-up)&day=\d{4}-\d{2}-\d{2}/,
  )
  // The tab goes back to the week
  await user.click(screen.getByRole('tab', { name: 'Brain Teasers' }))
  expect(here()).toBe('/questions?list=teasers')
})
