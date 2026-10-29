import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test, vi } from 'vitest'
import { storyQuestions } from '@/data/behavioral'
import { TOP_BAR_END } from '@/data/nav'
import { recordDrill, resetProgress } from '@/data/progress'
import { questionByNumber } from '@/data/questionIndex'
import { setRole } from '@/lib/role'
import { Home } from './Home'

const IB = 'Investment Banking'
const nextStep = () => within(screen.getByRole('region', { name: 'Your next step' }))
const nameOf = (n: string) => questionByNumber(n)!.q.replace(/\.$/, '')

// A day n calendar days from today (whatever daylight saving does in between), as a Date
const calendarDay = (n: number) => {
  const d = new Date()
  d.setDate(d.getDate() + n)
  return d
}

test('Your next step is one mock interview on what’s left of the stage, study and mocks mixed under it, the AI’s reason unread', async () => {
  setRole(IB)
  window.history.replaceState(null, '', '/home')
  const story = storyQuestions(IB)
  const reason = 'Your resume walk is the one you skip.'
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: true, json: async () => ({ id: `path:${story[1]}`, reason }) })),
  )
  const user = userEvent.setup()
  render(<Home />)
  // Where the stage stands is in the card's name; the strip's trail draws it, so the card has no bar
  const card = nextStep().getByRole('button', {
    name: /^Start mock interview: Your Story, 0 of \d+ done$/,
  })
  expect(card.querySelector('.meter-fill')).toBeNull()
  await vi.waitFor(() => expect(fetch).toHaveBeenCalledWith('/api/plan/next', expect.anything()), {
    timeout: 3000,
  })
  expect(card).not.toHaveTextContent(reason)
  // Under it, other things to do (no single questions): study sessions and mock interviews, mixed,
  // the icon saying which; a mock opens at its own setup
  const others = within(nextStep().getByRole('list', { name: 'Or instead' }))
  expect(others.queryByRole('button', { name: nameOf(story[1]) })).not.toBeInTheDocument()
  expect(others.getAllByRole('button', { name: /Study session/ }).length).toBeGreaterThan(0)
  await user.click(others.getAllByRole('button', { name: /Mock interview · \d+ min$/ })[0])
  expect(window.location.pathname).toBe('/mock-interviews/new')
  expect(window.location.search).toMatch(/^\?start=/)
  window.history.replaceState(null, '', '/home')
  await user.click(card)
  expect(window.location.pathname).toBe('/mock-interviews/new')
  const params = new URLSearchParams(window.location.search)
  expect(params.get('name')).toBe('Your Story')
  expect(params.get('q')?.split(',')).toEqual(story)
})

test('the strip under the greeting names the stage you are on and opens Path there', async () => {
  setRole(IB)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/home')
  render(<Home />)
  const strip = within(screen.getByRole('region', { name: 'Your stats at a glance' }))
  // No timeline of stages on Home: the one you're on, with the rest of it under Your next step
  expect(screen.queryByRole('region', { name: 'Your path' })).not.toBeInTheDocument()
  expect(strip.getByText('Intern')).toBeInTheDocument()
  // Counts are an icon over a number and its unit, no label words ("Drilled", "Level")
  expect(strip.getByRole('button', { name: '0 drilled' })).toHaveTextContent(/^0drilled$/)
  expect(strip.getByRole('button', { name: '0 nailed' })).toHaveTextContent(/^0nailed$/)
  expect(strip.getByRole('button', { name: '0 sessions' })).toHaveTextContent(/^0sessions$/)
  expect(strip.getByRole('button', { name: '0 mocks passed' })).toHaveTextContent(/^0mocks passed$/)
  for (const label of ['Drilled', 'Nailed It', 'Sessions', 'Mocks passed', 'Level'])
    expect(strip.queryByText(label)).not.toBeInTheDocument()
  // The level keeps its (i)
  expect(strip.getByRole('button', { name: 'How your level is worked out' })).toBeInTheDocument()
  // The five stages as icons on a line; where the path stands in words is in the cell's name
  await user.click(
    strip.getByRole('button', { name: /^Your Story, stage 1 of 5, just getting started$/ }),
  )
  expect(window.location.pathname).toBe('/path')
  expect(window.location.hash).toBe('#story')
})

test('Path: five stages as a map, the next step marked Start, each step opening its sealed drill that returns to Path', async () => {
  setRole(IB)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/path')
  render(<Home />)
  expect(screen.getByRole('heading', { level: 1, name: 'Path' })).toBeInTheDocument()
  expect(screen.getAllByRole('heading', { level: 2 }).map((h) => h.textContent)).toEqual([
    'Your Story, you’re here',
    'Core Technicals',
    'Depth',
    'Behavioral Stories',
    'Mock Interviews',
  ])
  // Every stage's steps are on the map, the first of the stage you're on marked to start
  const story = within(screen.getByRole('list', { name: 'Your Story steps' }))
  expect(story.getAllByRole('button')[0]).toHaveAttribute('aria-current', 'step')
  expect(story.getByText('Your Story trophy, not yet earned')).toBeInTheDocument()
  // A set says how far it's got; results are bands, never numbers
  const core = within(screen.getByRole('list', { name: 'Core Technicals steps' }))
  await user.click(core.getByRole('button', { name: /^Core Accounting: 0 of \d+$/ }))
  const url = new URL(window.location.href)
  expect(url.pathname).toMatch(/^\/questions\/ACC-/)
  expect(url.searchParams.get('set')).toBe('core:accounting')
  expect(url.searchParams.get('from')).toBe('/path')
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
  // Nothing started or starred yet: Quick actions offers a topic, and the resume: with no job,
  // bank or interview to tailor it for, raising its score (AI Coach is in the sidebar)
  const quick = within(screen.getByRole('region', { name: 'Quick actions' }))
  expect(quick.getByRole('button', { name: /^Drill a topic/ })).toBeInTheDocument()
  expect(quick.getByRole('button', { name: /^Improve your resume score/ })).toBeInTheDocument()
  expect(quick.queryByRole('button', { name: /^Ask AI Coach/ })).not.toBeInTheDocument()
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

test('Upcoming adds the interview in the date form (Interview, the firm optional) and counts down to it', async () => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const { setGoals } = await import('@/lib/goals')
  setRole(IB)
  setGoals({ interviewDate: null, bank: '', weeklyGoal: 20 })
  const user = userEvent.setup()
  render(<Home />)
  const upcoming = within(screen.getByRole('region', { name: 'Upcoming dates' }))
  // One row of cyan words, no question above it and no pill
  expect(upcoming.queryByRole('heading', { name: 'When is your interview?' })).toBeNull()
  const add = upcoming.getByRole('button', { name: 'Add your interview' })
  expect(add).not.toHaveClass('border')
  await user.click(add)
  // The same small form as every date, set to Interview: no role or weekly goal in it
  const form = within(upcoming.getByRole('form', { name: 'Add a date' }))
  expect(form.getByRole('combobox', { name: 'What' })).toHaveValue('interview')
  expect(form.getAllByRole('combobox')).toHaveLength(1)
  expect(form.getByRole('textbox', { name: 'Firm' })).toHaveFocus()
  await user.type(form.getByRole('textbox', { name: 'Firm' }), '  Goldman Sachs ')
  const date = calendarDay(10)
  const day = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`
  await user.type(form.getByLabelText('When'), day)
  await user.click(form.getByRole('button', { name: 'Save' }))
  expect(upcoming.getByText('Goldman Sachs').closest('.rounded-xl')).toHaveTextContent(
    /^Goldman Sachs\w{3}, \w{3} \d{1,2}10 days/,
  )
  expect(JSON.parse(localStorage.getItem('goals')!)).toMatchObject({
    bank: 'Goldman Sachs',
    interviewDate: day,
  })
  // The card itself opens the interview in the form: no Edit beside the plan row
  expect(upcoming.queryByRole('button', { name: 'Edit' })).not.toBeInTheDocument()
  await user.click(upcoming.getByRole('button', { name: /^Goldman Sachs.*edit$/ }))
  expect(
    within(upcoming.getByRole('form', { name: 'Edit Goldman Sachs' })).getByRole('combobox', {
      name: 'What',
    }),
  ).toHaveValue('interview')
  await user.click(upcoming.getByRole('button', { name: 'Cancel' }))
  // The plan row is a whole-row button: cyan words, an arrow, no "Plan it:" lead-in
  const plan = upcoming.getByRole('button', { name: 'Take the placement test' })
  expect(plan).toHaveClass('w-full')
  expect(upcoming.queryByText(/Plan it/)).not.toBeInTheDocument()
})

test('Upcoming lists the application dates still ahead, openings before closings, each opening to edit or delete', async () => {
  setRole(IB)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const { saveApplication } = await import('@/lib/applicationDates')
  const dayFrom = (n: number) => {
    const d = calendarDay(n)
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  }
  saveApplication({ firm: 'Lazard', kind: 'opens', date: dayFrom(27) })
  saveApplication({ firm: 'Old Bank', kind: 'closes', date: dayFrom(-2) })
  const user = userEvent.setup()
  render(<Home />)
  const upcoming = within(screen.getByRole('region', { name: 'Upcoming dates' }))
  const rows = () =>
    within(upcoming.getByRole('list', { name: 'Application dates' }))
      .getAllByRole('button')
      .map((b) => b.textContent)
  // A date already passed isn't listed
  expect(rows()).toEqual([expect.stringMatching(/^LazardOpens \w{3} \d{1,2}27 days$/)])

  await user.click(upcoming.getByRole('button', { name: 'Add a date' }))
  const form = within(upcoming.getByRole('form', { name: 'Add a date' }))
  expect(form.getByRole('textbox', { name: 'Firm' })).toHaveFocus()
  expect(form.getByRole('combobox', { name: 'What' })).toHaveValue('closes')
  await user.type(form.getByRole('textbox', { name: 'Firm' }), ' Goldman Sachs ')
  await user.type(form.getByLabelText('When'), dayFrom(11))
  await user.click(form.getByRole('button', { name: 'Save' }))
  // Openings come before closings, however soon
  expect(rows()).toEqual([
    expect.stringMatching(/^LazardOpens /),
    expect.stringMatching(/^Goldman SachsCloses \w{3} \d{1,2}11 days$/),
  ])
  // The dates live in the Applications tracker, one source for both pages
  const saved = JSON.parse(localStorage.getItem('applications')!) as {
    items: { firm: string; opens: string | null; closes: string | null }[]
  }
  expect(saved.items.find((a) => a.firm === 'Goldman Sachs')).toMatchObject({
    opens: null,
    closes: dayFrom(11),
  })

  await user.click(
    within(upcoming.getByRole('list', { name: 'Application dates' })).getByRole('button', {
      name: /^Goldman Sachs/,
    }),
  )
  await user.click(
    within(upcoming.getByRole('form', { name: 'Edit Goldman Sachs' })).getByRole('button', {
      name: 'Delete',
    }),
  )
  expect(rows()).toEqual([expect.stringMatching(/^LazardOpens /)])
})

// The tracker's entries are read once per module, so a test starts from none by telling it storage
// changed.
const noApplications = () => {
  localStorage.removeItem('applications')
  window.dispatchEvent(new StorageEvent('storage', { key: 'applications' }))
}

test('Upcoming follows the tracker: interview stages first, then openings, then closings, the rest after', async () => {
  setRole(IB)
  noApplications()
  const { blankApplication, saveApplication } = await import('@/data/applications')
  const dayFrom = (n: number) => {
    const d = calendarDay(n)
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  }
  const add = (firm: string, patch: object) =>
    saveApplication({ ...blankApplication(firm, 'sa-2027'), ...patch })
  add('Lazard', { opens: dayFrom(27), starred: true })
  // Starred and open now by its own dates, starred with no date at all
  add('Jefferies', { opens: dayFrom(-9), starred: true })
  add('Evercore', { starred: true })
  // Not starred: listed for its date ahead only
  add('Moelis & Company', { closes: dayFrom(5) })
  add('Old Bank', { closes: dayFrom(-2) })
  // At an interview stage in the tracker: listed first, starred or not
  add('Centerview Partners', { stage: 'interview' })
  render(<Home />)
  const list = within(
    within(screen.getByRole('region', { name: 'Upcoming dates' })).getByRole('list', {
      name: 'Application dates',
    }),
  )
  expect(list.getAllByRole('button').map((b) => b.textContent)).toEqual([
    'Centerview PartnersFace-to-face Interview',
    expect.stringMatching(/^LazardOpens \w{3} \d{1,2}27 days$/),
    expect.stringMatching(/^Moelis & CompanyCloses \w{3} \d{1,2}5 days$/),
    'Evercore',
    'JefferiesOpen',
  ])
  // The banks' rows are words only: the interview above keeps the one icon
  expect(list.getByRole('button', { name: /^Lazard/ }).querySelector('svg')).toBeNull()
  // Nothing to say about the program while a bank is there once
  expect(list.queryByText(/Summer Analyst/)).toBeNull()
})

test('Upcoming names the program only when a bank is there twice', async () => {
  setRole(IB)
  noApplications()
  const { toggleStar } = await import('@/data/applications')
  toggleStar('Lazard', 'sa-2027')
  toggleStar('Lazard', 'sa-2028')
  toggleStar('Evercore', 'sa-2028')
  render(<Home />)
  const list = within(screen.getByRole('list', { name: 'Application dates' }))
  expect(list.getAllByRole('button').map((b) => b.textContent)).toEqual([
    'Evercore',
    'Lazard · Summer Analyst 2027',
    'Lazard · Summer Analyst 2028',
  ])
})

test('a starred bank with no date opens its form to add one, which lands on that entry', async () => {
  setRole(IB)
  noApplications()
  const { toggleStar } = await import('@/data/applications')
  toggleStar('Evercore', 'sa-2028')
  const user = userEvent.setup()
  render(<Home />)
  await user.click(screen.getByRole('button', { name: 'Evercore' }))
  const form = within(screen.getByRole('form', { name: 'Add a date' }))
  expect(form.getByRole('textbox', { name: 'Firm' })).toHaveValue('Evercore')
  // Nothing saved yet to delete
  expect(form.queryByRole('button', { name: 'Delete' })).toBeNull()
  const date = calendarDay(12)
  await user.type(
    form.getByLabelText('When'),
    `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`,
  )
  await user.click(form.getByRole('button', { name: 'Save' }))
  expect(
    screen.getByRole('button', { name: /^Evercore ?Closes \w{3} \d{1,2} ?12 days$/ }),
  ).toBeInTheDocument()
  const { items } = JSON.parse(localStorage.getItem('applications')!)
  expect(items).toMatchObject([{ firm: 'Evercore', program: 'sa-2028', starred: true }])
})

test('with no bank starred and no date, Upcoming sends the student to the tracker', async () => {
  setRole(IB)
  noApplications()
  window.history.replaceState(null, '', '/home')
  const user = userEvent.setup()
  render(<Home />)
  const upcoming = within(screen.getByRole('region', { name: 'Upcoming dates' }))
  // A plus still adds a date by hand
  expect(upcoming.getByRole('button', { name: 'Add a date' })).toBeInTheDocument()
  const row = upcoming.getByRole('button', { name: 'Star banks to follow' })
  expect(row.querySelector('svg')).not.toBeNull()
  expect(upcoming.queryByText('Add an application date')).toBeNull()
  await user.click(row)
  expect(window.location.pathname).toBe('/applications')
})

test('the role picker is just its select, and Home has no "Preparing for" words', () => {
  setRole(IB)
  render(<Home />)
  expect(screen.getByRole('combobox', { name: 'Role' })).toHaveValue(IB)
  expect(screen.queryByText('Preparing for')).not.toBeInTheDocument()
})

test('the strip draws the stages as a track: the one you are on larger, the rest muted, the checklist hidden when narrow', () => {
  setRole(IB)
  render(<Home />)
  const trail = within(screen.getByRole('region', { name: 'Your stats at a glance' })).getByRole(
    'button',
    { name: /^Your Story, stage 1 of 5/ },
  )
  const icons = [...trail.querySelectorAll('svg')]
  expect(icons.map((i) => i.getAttribute('width'))).toEqual(['22', '18', '18', '18', '18'])
  expect(icons[0]).toHaveClass('text-brand')
  expect(icons[1]).toHaveClass('text-icon-muted')
  // Under 576px the card stands alone
  expect(nextStep().getByRole('list', { name: 'Or instead' })).toHaveClass('@max-xl:hidden')
})

test('Weekly goal: the pencil puts − and + beside the ring, each step saved at once; once reached the ring is green with a check, no "By Saturday" or "Reached"', async () => {
  resetProgress()
  setRole(IB)
  const { setGoals, currentGoals } = await import('@/lib/goals')
  setGoals({ interviewDate: null, bank: '', weeklyGoal: 10 })
  const user = userEvent.setup()
  const { unmount } = render(<Home />)
  let week = within(screen.getByRole('region', { name: 'Weekly goal' }))
  expect(week.queryByText(/Goal reached/)).not.toBeInTheDocument()
  unmount()
  for (let i = 1; i <= 10; i++)
    recordDrill(questionByNumber(`ACC-${i}`)!.id, { verdict: 'almost', points: ['hit', 'missed'] })
  render(<Home />)
  week = within(screen.getByRole('region', { name: 'Weekly goal' }))
  expect(week.getByText(/^Goal reached/)).toHaveClass('sr-only')
  expect(week.queryByText('By Saturday')).not.toBeInTheDocument()
  expect(week.queryByText('Reached')).not.toBeInTheDocument()
  // Nothing to edit until the pencil; no form, no list, no Save
  expect(week.queryByRole('button', { name: /^(Raise|Lower) weekly goal$/ })).toBeNull()
  const pencil = week.getByRole('button', { name: 'Change weekly goal' })
  await user.click(pencil)
  expect(pencil).toHaveAttribute('aria-pressed', 'true')
  expect(week.queryByRole('combobox')).toBeNull()
  expect(week.queryByRole('button', { name: /Save|Cancel/ })).toBeNull()
  await user.click(week.getByRole('button', { name: 'Raise weekly goal' }))
  await user.click(week.getByRole('button', { name: 'Raise weekly goal' }))
  expect(currentGoals()).toMatchObject({ weeklyGoal: 20, interviewDate: null, bank: '' })
  expect(week.getByText(/^of 20/)).toBeInTheDocument()
  for (let i = 0; i < 3; i++)
    await user.click(week.getByRole('button', { name: 'Lower weekly goal' }))
  expect(currentGoals().weeklyGoal).toBe(5)
  expect(week.getByRole('button', { name: 'Lower weekly goal' })).toBeDisabled()
  // Done (the pencil, now a check) or Escape puts the ring back alone
  await user.click(pencil)
  expect(week.queryByRole('button', { name: 'Raise weekly goal' })).toBeNull()
})

test('Weak spots: whole-row buttons ending in cyan words, with no count and no evidence text', async () => {
  resetProgress()
  setRole(IB)
  // Two drills that missed the same concept
  recordDrill(questionByNumber('ACC-5')!.id, {
    verdict: 'almost',
    points: ['hit', 'hit', 'missed'],
  })
  recordDrill(questionByNumber('ACC-6')!.id, {
    verdict: 'almost',
    points: questionByNumber('ACC-6')!
      .keyPoints!.filter((p) => !/^Watch out/.test(p))
      .map(() => 'missed'),
  })
  render(<Home />)
  const weak = within(screen.getByRole('region', { name: 'Weak spots' }))
  expect(weak.getByRole('heading', { name: 'Weak spots' }).nextElementSibling).toBeNull()
  const row = weak.getAllByRole('button')[0]
  // What was missed is in the row's name, not on its face
  expect(row).toHaveAccessibleName(/^(Learn|Test yourself): .+, \d+ missed/)
  expect(row).not.toHaveTextContent(/missed|Shaky/)
  expect(row).toHaveTextContent(/(Learn|Test yourself)$/)
  expect(row).not.toHaveClass('border')
  // A mock interview is started from Quick actions, not from its history
  expect(
    within(screen.getByRole('region', { name: 'Mock interviews' })).queryByRole('button'),
  ).not.toBeInTheDocument()
})

test('Score trend: no subtitle, band marks on the gridlines, and one short line while it is empty', () => {
  resetProgress()
  setRole(IB)
  const { unmount } = render(<Home />)
  let trend = within(screen.getByRole('region', { name: 'Score trend' }))
  expect(trend.queryByText('How your drills went, by week')).not.toBeInTheDocument()
  expect(trend.getByText('After your first drill')).toBeInTheDocument()
  // The scale's marks stay, their names for screen readers
  expect(trend.getAllByText(/^(Nailed It|Almost There|Shaky)$/)).toHaveLength(3)
  expect(trend.queryByRole('button')).not.toBeInTheDocument()
  unmount()
  recordDrill(questionByNumber('ACC-5')!.id, { verdict: 'ready', points: ['hit', 'hit', 'hit'] })
  render(<Home />)
  trend = within(screen.getByRole('region', { name: 'Score trend' }))
  // This week: its name, a mark and the band; the sentence with the answer count is for screen readers
  expect(trend.getByText(/on average across 1 answer$/)).toHaveClass('sr-only')
  expect(
    trend.getByRole('button', { name: /^This week: Nailed It on average across 1 answer$/ }),
  ).toBeInTheDocument()
})

test('Achievements names the badge you are nearest to, without how it is earned', () => {
  resetProgress()
  setRole(IB)
  render(<Home />)
  const card = screen.getByRole('region', { name: 'Achievements' })
  const next = within(card).getByText(/^Next:$/).parentElement!
  const copy = next.cloneNode(true) as Element
  copy.querySelectorAll('.sr-only').forEach((n) => n.remove())
  expect(copy.textContent).not.toContain('·')
  expect(copy.textContent).toMatch(/^\S.*\S$/)
})

test('Path goes from its title (the role beside it) straight to the map', () => {
  setRole(IB)
  window.history.replaceState(null, '', '/path')
  render(<Home />)
  expect(screen.queryByText('Just getting started')).not.toBeInTheDocument()
  const title = screen.getByRole('heading', { level: 1, name: 'Path' })
  expect(title.parentElement).toContainElement(screen.getByRole('combobox', { name: 'Role' }))
})

test('Upcoming: a passed interview is one row to update, no pill', async () => {
  setRole(IB)
  const { setGoals } = await import('@/lib/goals')
  setGoals({ interviewDate: '2020-01-15', bank: '', weeklyGoal: 20 })
  const user = userEvent.setup()
  render(<Home />)
  const row = within(screen.getByRole('region', { name: 'Upcoming dates' })).getByRole('button', {
    name: /^Your interview on Jan 15 has passedUpdate the date$/,
  })
  expect(row).not.toHaveClass('border')
  await user.click(row)
  expect(screen.getByRole('combobox', { name: 'What' })).toHaveValue('interview')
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
