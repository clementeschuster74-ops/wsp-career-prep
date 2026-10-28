import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test, vi } from 'vitest'
import { storyQuestions } from '@/data/behavioral'
import { TOP_BAR_END } from '@/data/nav'
import { questionByNumber } from '@/data/questionIndex'
import { setRole } from '@/lib/role'
import { Home } from './Home'

const IB = 'Investment Banking'
const upNext = () => within(screen.getByRole('region', { name: 'Up next' }))
const nameOf = (n: string) => questionByNumber(n)!.q.replace(/\.$/, '')

test('without AI, Up next is the first unfinished item of the stage you are on, with no reason', async () => {
  setRole(IB)
  window.history.replaceState(null, '', '/home')
  const ask = vi.fn(async () => ({ ok: false }))
  vi.stubGlobal('fetch', ask)
  render(<Home />)
  const first = nameOf(storyQuestions(IB)[0])
  expect(
    upNext().getByRole('button', { name: `Continue: ${first}. Answer it for the first time` }),
  ).toBeInTheDocument()
  await vi.waitFor(() => expect(ask).toHaveBeenCalledWith('/api/plan/next', expect.anything()), {
    timeout: 3000,
  })
  expect(upNext().queryByText(/Picked by AI/)).not.toBeInTheDocument()
})

test('the AI’s pick among the stage’s items replaces it, with no label or reason to read', async () => {
  setRole(IB)
  const second = storyQuestions(IB)[1]
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({
      ok: true,
      json: async () => ({ id: `path:${second}`, reason: 'Your resume walk is the one you skip.' }),
    })),
  )
  render(<Home />)
  // The stage's other items are listed under the card, so wait for the pick itself
  const pick = await upNext().findByRole(
    'button',
    { name: `Continue: ${nameOf(second)}. Answer it for the first time` },
    { timeout: 3000 },
  )
  expect(pick).not.toHaveTextContent('Your resume walk is the one you skip.')
  expect(upNext().queryByText(/Picked by AI/)).not.toBeInTheDocument()
})

test('the strip under the greeting names the stage you are on and opens Your path there', async () => {
  setRole(IB)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/home')
  render(<Home />)
  const strip = within(screen.getByRole('region', { name: 'Where you stand' }))
  // No timeline of stages on Home: the one you're on, with the rest of it under Up next
  expect(screen.queryByRole('region', { name: 'Your path' })).not.toBeInTheDocument()
  expect(strip.getByText('Intern')).toBeInTheDocument()
  expect(strip.getByRole('button', { name: '0 drilled' })).toBeInTheDocument()
  expect(strip.getByRole('button', { name: '0 mocks passed' })).toBeInTheDocument()
  await user.click(strip.getByRole('button', { name: /^Your Story, stage 1 of 5$/ }))
  expect(window.location.pathname).toBe('/home/path')
  expect(window.location.hash).toBe('#story')
})

test('Your path: five stages, the one you’re on open, each item opening its sealed drill that returns to Your path', async () => {
  setRole(IB)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/home/path')
  render(<Home />)
  const path = within(screen.getByRole('list', { name: 'Your path to ready' }))
  expect(path.getAllByRole('heading', { level: 2 }).map((h) => h.textContent)).toEqual([
    'Your Story',
    'Core Technicals',
    'Depth',
    'Behavioral Stories',
    'Mock Interviews',
  ])
  // Only the stage you're on starts open; the others fold to a line
  expect(screen.getByRole('list', { name: 'Your Story checklist' })).toBeInTheDocument()
  expect(screen.queryByRole('list', { name: 'Core Technicals checklist' })).not.toBeInTheDocument()
  await user.click(screen.getAllByRole('button', { name: /^Show checklist/ })[0])
  // Results as bands, never numbers
  const core = within(screen.getByRole('list', { name: 'Core Technicals checklist' }))
  await user.click(core.getByRole('button', { name: /^Accounting: 0 of \d+$/ }))
  const url = new URL(window.location.href)
  expect(url.pathname).toMatch(/^\/questions\/ACC-/)
  expect(url.searchParams.get('set')).toBe('core:accounting')
  expect(url.searchParams.get('from')).toBe('/home/path')
  expect(url.searchParams.get('drill')).toBe('1')
})

test('the practice streak is in the top bar, grey at 0, and opens the last seven days with a nudge', async () => {
  setRole(IB)
  const user = userEvent.setup()
  render(<Home />)
  const flame = screen.getByRole('button', {
    name: 'Practice streak, 0 days in a row, not practiced today',
  })
  expect(flame).toHaveAttribute('aria-expanded', 'false')
  await user.click(flame)
  expect(flame).toHaveAttribute('aria-expanded', 'true')
  const streak = within(screen.getByRole('dialog', { name: 'Practice streak' }))
  expect(streak.getByText('days in a row')).toBeInTheDocument()
  const days = streak.getAllByRole('listitem')
  expect(days).toHaveLength(7)
  expect(days[6]).toHaveAccessibleName(/: not yet$/)
  expect(streak.getByRole('button', { name: /Answer a question to start one/ })).toBeInTheDocument()
  // Nothing started or starred yet: Quick actions offers a topic and the AI Coach instead
  const quick = within(screen.getByRole('region', { name: 'Quick actions' }))
  expect(quick.getByRole('button', { name: /^Drill a topic/ })).toBeInTheDocument()
  expect(quick.getByRole('button', { name: /^Ask AI Coach/ })).toBeInTheDocument()
  expect(quick.queryByRole('button', { name: /^Jump back in/ })).not.toBeInTheDocument()
})

test('on phones the streak goes in the app bar the sidebar keeps for it', () => {
  setRole(IB)
  vi.stubGlobal('matchMedia', (query: string) => ({
    matches: query === '(max-width: 900px)',
    addEventListener() {},
    removeEventListener() {},
  }))
  const bar = document.body.appendChild(document.createElement('div'))
  bar.id = TOP_BAR_END
  render(<Home />)
  expect(within(bar).getByRole('button', { name: /^Practice streak, / })).toBeInTheDocument()
  bar.remove()
  vi.unstubAllGlobals()
})

test('Upcoming asks the role, bank and date of the interview, and counts down to it', async () => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const { ROLES } = await import('@/data/curriculum')
  const { setGoals } = await import('@/lib/goals')
  setRole(ROLES[0])
  setGoals({ interviewDate: null, bank: '', weeklyGoal: 20 })
  const user = userEvent.setup()
  render(<Home />)
  const upcoming = within(screen.getByRole('region', { name: 'Upcoming' }))
  expect(upcoming.getByRole('heading', { name: 'When is your interview?' })).toBeInTheDocument()
  await user.click(upcoming.getByRole('button', { name: 'Add your interview' }))
  expect(screen.getByRole('combobox', { name: 'Interviewing for' })).toHaveFocus()
  await user.selectOptions(screen.getByRole('combobox', { name: 'Interviewing for' }), ROLES[1])
  await user.type(screen.getByRole('textbox', { name: /^Bank/ }), '  Goldman Sachs ')
  const date = new Date(Date.now() + 10 * 86_400_000)
  const day = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`
  await user.type(screen.getByLabelText('Interview date'), day)
  await user.click(screen.getByRole('button', { name: 'Save' }))
  expect(upcoming.getByText('Goldman Sachs').closest('.rounded-xl')).toHaveTextContent(
    /^Goldman Sachs\w{3}, \w{3} \d{1,2}10 days/,
  )
  expect(JSON.parse(localStorage.getItem('goals')!)).toMatchObject({ bank: 'Goldman Sachs' })
  expect(screen.getByRole('combobox', { name: 'Role' })).toHaveValue(ROLES[1])
})

test('Upcoming lists the application dates still ahead, soonest first, each opening to edit or delete', async () => {
  setRole(IB)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const { saveApplication } = await import('@/lib/applicationDates')
  const dayFrom = (n: number) => {
    const d = new Date(Date.now() + n * 86_400_000)
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  }
  saveApplication({ firm: 'Lazard', kind: 'opens', date: dayFrom(27) })
  saveApplication({ firm: 'Old Bank', kind: 'closes', date: dayFrom(-2) })
  const user = userEvent.setup()
  render(<Home />)
  const upcoming = within(screen.getByRole('region', { name: 'Upcoming' }))
  const rows = () =>
    within(upcoming.getByRole('list', { name: 'Application dates' }))
      .getAllByRole('button')
      .map((b) => b.textContent)
  // A date already passed isn't listed
  expect(rows()).toEqual([expect.stringMatching(/^Lazard · Opens .+27 days$/)])

  await user.click(upcoming.getByRole('button', { name: 'Add a date' }))
  const form = within(upcoming.getByRole('form', { name: 'Add an application date' }))
  expect(form.getByRole('textbox', { name: 'Firm' })).toHaveFocus()
  await user.type(form.getByRole('textbox', { name: 'Firm' }), ' Goldman Sachs ')
  await user.type(form.getByLabelText('Date'), dayFrom(11))
  await user.click(form.getByRole('button', { name: 'Save' }))
  expect(rows()).toEqual([
    expect.stringMatching(/^Goldman Sachs · Closes .+11 days$/),
    expect.stringMatching(/^Lazard · Opens /),
  ])
  // The dates live in the Applications tracker, one source for both pages
  const saved = JSON.parse(localStorage.getItem('applications')!) as {
    items: { firm: string; opens: string | null; closes: string | null }[]
  }
  expect(saved.items.find((a) => a.firm === 'Goldman Sachs')).toMatchObject({
    opens: null,
    closes: dayFrom(11),
  })

  await user.click(upcoming.getByRole('button', { name: /^Goldman Sachs/ }))
  await user.click(
    within(upcoming.getByRole('form', { name: 'Edit Goldman Sachs' })).getByRole('button', {
      name: 'Delete',
    }),
  )
  expect(rows()).toEqual([expect.stringMatching(/^Lazard · /)])
})

// Chrome 155 returns a promise from scrollTo; an effect that returns it breaks React on unmount,
// and every click after that does nothing until a reload.
test('Home unmounts cleanly where scrollTo returns a promise', () => {
  setRole(IB)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  window.history.replaceState(null, '', '/home')
  const scroll = vi.spyOn(window, 'scrollTo').mockReturnValue(Promise.resolve() as never)
  expect(() => render(<Home />).unmount()).not.toThrow()
  scroll.mockRestore()
})
