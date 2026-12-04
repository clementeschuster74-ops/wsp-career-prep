import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test, vi } from 'vitest'
import { storyQuestions } from '@/data/behavioral'
import { TOP_BAR_END } from '@/data/nav'
import { recordDrill, resetProgress } from '@/data/progress'
import { questionByNumber } from '@/data/questionText'
import { withKeyPoints } from '@/data/rubrics'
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

// The interview's row leads the list, whatever an earlier test set it to
const INTERVIEW_ROW = expect.stringMatching(/interview/i)

test('Your next step is one mock interview on what’s left of the stage, study and mocks mixed in Study, the AI’s reason unread', async () => {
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
  // Where the stage stands is in the button's name; Path draws it, so the card has no bar
  const card = nextStep().getByRole('button', {
    name: /^Start mock interview: Your Story, 0 of \d+ done$/,
  })
  expect(card.querySelector('.meter-fill')).toBeNull()
  await vi.waitFor(() => expect(fetch).toHaveBeenCalledWith('/api/plan/next', expect.anything()), {
    timeout: 3000,
  })
  expect(card).not.toHaveTextContent(reason)
  // The name and the button only: no "Mock interview · 5 questions" line
  expect(nextStep().queryByText(/^Mock interview ·/)).not.toBeInTheDocument()
  expect(nextStep().queryByText(nameOf(story[1]))).not.toBeInTheDocument()
  window.history.replaceState(null, '', '/home')
  await user.click(card)
  expect(window.location.pathname).toBe('/mock-interviews/new')
  const params = new URLSearchParams(window.location.search)
  expect(params.get('name')).toBe('Your Story')
  expect(params.get('q')?.split(',')).toEqual(story)
})

test('the top bar shows your level with its bar and (i), no counts, no next-level pill and no role picker', () => {
  setRole(IB)
  window.history.replaceState(null, '', '/home')
  render(<Home />)
  // No timeline of stages on Home: Path has them
  expect(screen.queryByRole('region', { name: 'Your path' })).not.toBeInTheDocument()
  // What the next level takes is in the name, not on its face
  const level = within(
    screen.getByRole('region', { name: /^Your level: Intern, \d+ questions to Analyst$/ }),
  )
  expect(level.getByText('Intern')).toBeInTheDocument()
  expect(level.queryByText(/Analyst/)).not.toBeInTheDocument()
  expect(level.getByRole('button', { name: 'How your level is worked out' })).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: '0 drilled' })).not.toBeInTheDocument()
  // The role is switched in the profile menu
  expect(screen.queryByRole('combobox', { name: 'Role' })).not.toBeInTheDocument()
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

test('the top bar shows the 84-day fire and opens the real streak: the last seven days with a nudge', async () => {
  setRole(IB)
  const user = userEvent.setup()
  render(<Home />)
  // A fixed display: the lit fire of an 84-day run and 84 beside it, for every student
  const flame = screen.getByRole('button', { name: 'Practice streak, 84 days in a row' })
  expect(flame).toHaveTextContent(/^84$/)
  expect(flame.querySelector('.streak-flame')).toHaveAttribute('data-lit')
  expect(flame).toHaveAttribute('aria-expanded', 'false')
  await user.click(flame)
  expect(flame).toHaveAttribute('aria-expanded', 'true')
  const streak = within(screen.getByRole('dialog', { name: 'Practice streak' }))
  expect(streak.getByText('days in a row')).toBeInTheDocument()
  const days = streak.getAllByRole('listitem')
  expect(days).toHaveLength(7)
  expect(days[6]).toHaveAccessibleName(/: not yet$/)
  expect(streak.getByRole('button', { name: /Answer a question to start one/ })).toBeInTheDocument()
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

test('Coming up adds the interview in the date form (Interview, the firm optional) and counts down to it', async () => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const { setGoals } = await import('@/lib/goals')
  setRole(IB)
  setGoals({ interviewDate: null, bank: '', weeklyGoal: 20 })
  const user = userEvent.setup()
  render(<Home />)
  const upcoming = within(screen.getByRole('region', { name: 'Coming up' }))
  // One row with its icon and what it's for, no question above it and no pill
  expect(upcoming.queryByRole('heading', { name: 'When is your interview?' })).toBeNull()
  const add = upcoming.getByRole('button', { name: /^Add your interview/ })
  expect(add).not.toHaveClass('border')
  await user.click(add)
  // The same small form as every date, set to Interview: no role or weekly goal in it
  const form = within(screen.getByRole('form', { name: 'Add a date' }))
  expect(form.getByRole('combobox', { name: 'What' })).toHaveValue('interview')
  expect(form.getAllByRole('combobox')).toHaveLength(1)
  expect(form.getByRole('textbox', { name: 'Firm' })).toHaveFocus()
  await user.type(form.getByRole('textbox', { name: 'Firm' }), '  Goldman Sachs ')
  const date = calendarDay(10)
  const day = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`
  await user.type(form.getByLabelText('When'), day)
  await user.click(form.getByRole('button', { name: 'Save' }))
  // The firm, and the countdown in a pill
  expect(upcoming.getByRole('button', { name: /^Goldman Sachs/ })).toHaveTextContent(
    /^Goldman SachsInterview · 10 days, \w{3}, \w{3} \d{1,2}, edit$/,
  )
  expect(JSON.parse(localStorage.getItem('goals')!)).toMatchObject({
    bank: 'Goldman Sachs',
    interviewDate: day,
  })
  // The row itself opens the interview in the form: no Edit beside it
  expect(upcoming.queryByRole('button', { name: 'Edit' })).not.toBeInTheDocument()
  await user.click(upcoming.getByRole('button', { name: /^Goldman Sachs.*edit$/ }))
  expect(
    within(screen.getByRole('form', { name: 'Edit Goldman Sachs' })).getByRole('combobox', {
      name: 'What',
    }),
  ).toHaveValue('interview')
  await user.click(screen.getByRole('button', { name: 'Cancel' }))
  // With the interview set, This week's row is the way to the plan: cyan words and an arrow
  const week = within(screen.getByRole('region', { name: 'This week' }))
  expect(week.getByRole('button', { name: 'Take the placement test' })).toHaveClass('w-full')
  expect(week.queryByText(/Plan it/)).not.toBeInTheDocument()
})

test('Coming up lists the application dates still ahead, openings before closings, each opening to edit or delete', async () => {
  setRole(IB)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const { setGoals } = await import('@/lib/goals')
  setGoals({ interviewDate: null, bank: '', weeklyGoal: 20 })
  const { saveApplication } = await import('@/lib/applicationDates')
  const dayFrom = (n: number) => {
    const d = calendarDay(n)
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  }
  saveApplication({ firm: 'Lazard', kind: 'opens', date: dayFrom(27) })
  saveApplication({ firm: 'Old Bank', kind: 'closes', date: dayFrom(-2) })
  const user = userEvent.setup()
  render(<Home />)
  const upcoming = within(screen.getByRole('region', { name: 'Coming up' }))
  const rows = () =>
    within(upcoming.getByRole('list', { name: 'Dates coming up' }))
      .getAllByRole('button')
      .map((b) => b.textContent)
  // The interview's row first; a date already passed isn't listed
  expect(rows()).toEqual([INTERVIEW_ROW, expect.stringMatching(/^LazardOpens \w{3} \d{1,2}$/)])

  // Without an interview there is no plus: its row opens the form, and What takes any kind
  expect(upcoming.queryByRole('button', { name: 'Add a date' })).toBeNull()
  await user.click(upcoming.getByRole('button', { name: /^Add your interview/ }))
  const form = within(screen.getByRole('form', { name: 'Add a date' }))
  expect(form.getByRole('textbox', { name: 'Firm' })).toHaveFocus()
  await user.selectOptions(form.getByRole('combobox', { name: 'What' }), 'closes')
  await user.type(form.getByRole('textbox', { name: 'Firm' }), ' Goldman Sachs ')
  await user.type(form.getByLabelText('When'), dayFrom(11))
  await user.click(form.getByRole('button', { name: 'Save' }))
  // Openings come before closings, however soon
  expect(rows()).toEqual([
    INTERVIEW_ROW,
    expect.stringMatching(/^LazardOpens /),
    expect.stringMatching(/^Goldman SachsCloses \w{3} \d{1,2}$/),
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
    within(upcoming.getByRole('list', { name: 'Dates coming up' })).getByRole('button', {
      name: /^Goldman Sachs/,
    }),
  )
  await user.click(
    within(screen.getByRole('form', { name: 'Edit Goldman Sachs' })).getByRole('button', {
      name: 'Delete',
    }),
  )
  expect(rows()).toEqual([INTERVIEW_ROW, expect.stringMatching(/^LazardOpens /)])
})

// The tracker's entries are read once per module, so a test starts from none by telling it storage
// changed.
const noApplications = () => {
  localStorage.removeItem('applications')
  window.dispatchEvent(new StorageEvent('storage', { key: 'applications' }))
}

test('Coming up follows the tracker: interview stages first, then openings, then closings, the rest after', async () => {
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
    within(screen.getByRole('region', { name: 'Coming up' })).getByRole('list', {
      name: 'Dates coming up',
    }),
  )
  // Three rows fit the card: the interview's, the first bank, and the rest a row away
  expect(list.getAllByRole('button').map((b) => b.textContent)).toEqual([
    INTERVIEW_ROW,
    'Centerview PartnersFace-to-face Interview',
    '4 more in Applications',
  ])
  // The banks' rows are words and a pill, no icon
  expect(list.getByRole('button', { name: /^Centerview/ }).querySelector('svg')).toBeNull()
  // Nothing to say about the program while a bank is there once
  expect(list.queryByText(/Summer Analyst/)).toBeNull()
})

test('Coming up names the program only when a bank is there twice', async () => {
  setRole(IB)
  noApplications()
  const { toggleStar } = await import('@/data/applications')
  toggleStar('Lazard', 'sa-2027')
  toggleStar('Lazard', 'sa-2028')
  render(<Home />)
  const list = within(screen.getByRole('list', { name: 'Dates coming up' }))
  expect(list.getAllByRole('button').map((b) => b.textContent)).toEqual([
    INTERVIEW_ROW,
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
    screen.getByRole('button', { name: /^Evercore ?Closes \w{3} \d{1,2}$/ }),
  ).toBeInTheDocument()
  const { items } = JSON.parse(localStorage.getItem('applications')!)
  expect(items).toMatchObject([{ firm: 'Evercore', program: 'sa-2028', starred: true }])
})

test('with no bank starred and no date, Coming up sends the student to the tracker', async () => {
  setRole(IB)
  noApplications()
  window.history.replaceState(null, '', '/home')
  const user = userEvent.setup()
  render(<Home />)
  const upcoming = within(screen.getByRole('region', { name: 'Coming up' }))
  // No plus beside the row that adds a date already
  expect(upcoming.queryByRole('button', { name: 'Add a date' })).toBeNull()
  const row = upcoming.getByRole('button', { name: 'Star banks to follow' })
  expect(row.querySelector('svg')).not.toBeNull()
  expect(upcoming.queryByText('Add an application date')).toBeNull()
  await user.click(row)
  expect(window.location.pathname).toBe('/applications')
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

test('Weak spots: three whole-row buttons, the name and an arrow, with no count and no evidence text', async () => {
  resetProgress()
  setRole(IB)
  // Two drills that missed the same concept
  recordDrill(questionByNumber('ACC-5')!.id, {
    verdict: 'almost',
    points: ['hit', 'hit', 'missed'],
  })
  recordDrill(questionByNumber('ACC-6')!.id, {
    verdict: 'almost',
    points: withKeyPoints(questionByNumber('ACC-6')!)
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
  expect(row).not.toHaveTextContent(/Learn|Test yourself/)
  expect(row.querySelector('svg')).not.toBeNull()
  expect(row).not.toHaveClass('border')
  expect(weak.getAllByRole('button').length).toBeLessThanOrEqual(3)
  // A mock interview is started from Your next step, not from its history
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

// The card's file is its own (lib/lazyPage), so it arrives a moment after Home.
test('Achievements is the count and the badges, with no progress row under them', async () => {
  resetProgress()
  setRole(IB)
  render(<Home />)
  const card = await screen.findByRole('region', { name: 'Achievements' })
  expect(within(card).getByRole('list', { name: 'First to earn' })).toBeInTheDocument()
  expect(within(card).queryByText(/^Next:/)).not.toBeInTheDocument()
})

test('Achievements names the next badge with how far along it is, once one is earned', async () => {
  resetProgress()
  setRole(IB)
  recordDrill(questionByNumber('ACC-5')!.id, { verdict: 'ready', points: ['hit', 'hit', 'hit'] })
  render(<Home />)
  const list = within(await screen.findByRole('region', { name: 'Achievements' })).getByRole(
    'list',
    { name: 'Latest earned and next' },
  )
  expect(within(list).getByLabelText(/^Next: .+, \d+ of \d+$/)).toBeInTheDocument()
})

test('Path goes from its title (the role beside it) straight to the map', () => {
  setRole(IB)
  window.history.replaceState(null, '', '/path')
  render(<Home />)
  expect(screen.queryByText('Just getting started')).not.toBeInTheDocument()
  const title = screen.getByRole('heading', { level: 1, name: 'Path' })
  expect(title.parentElement).toContainElement(screen.getByRole('combobox', { name: 'Role' }))
})

test('Coming up: a passed interview is one row to update, no pill', async () => {
  setRole(IB)
  const { setGoals } = await import('@/lib/goals')
  setGoals({ interviewDate: '2020-01-15', bank: '', weeklyGoal: 20 })
  const user = userEvent.setup()
  render(<Home />)
  const row = within(screen.getByRole('region', { name: 'Coming up' })).getByRole('button', {
    name: /^Your interview on Jan 15 has passedUpdate the date$/,
  })
  expect(row).not.toHaveClass('border')
  await user.click(row)
  expect(screen.getByRole('combobox', { name: 'What' })).toHaveValue('interview')
})

test('This week lists the plan’s week, done ones ticked; the count opens the whole plan', async () => {
  resetProgress()
  setRole(IB)
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  const { setGoals } = await import('@/lib/goals')
  const { savePlan } = await import('@/data/progress')
  const { CURRICULA } = await import('@/data/curriculum')
  const { dayKey } = await import('@/data/activity')
  const lesson = CURRICULA.Accounting[0].lessons[0]
  const interviewDate = dayKey(calendarDay(20).getTime())
  setGoals({ interviewDate, bank: '', weeklyGoal: 5 })
  savePlan({
    role: IB,
    interviewDate,
    weeklyGoal: 5,
    start: dayKey(Date.now()),
    createdAt: Date.now() - 1000,
    by: 'rules',
    summary: '',
    weeks: [
      {
        focus: 'Accounting',
        sessions: [lesson.id],
        questions: ['ACC-1', 'ACC-2'],
        mocks: ['technical'],
      },
    ],
  })
  recordDrill(questionByNumber('ACC-1')!.id, { verdict: 'ready', points: ['hit'] })
  recordDrill(questionByNumber('ACC-2')!.id, { verdict: 'ready', points: ['hit'] })
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/home')
  render(<Home />)
  const week = within(screen.getByRole('region', { name: 'This week' }))
  // A session, the week's questions together, then the mock
  expect(week.getAllByRole('listitem').map((li) => li.textContent)).toEqual([
    `${lesson.title}, Study session`,
    '2 questions, 2 of 2 drilled, done',
    'A technical mock, Mock interview',
  ])
  const chip = week.getByRole('button', { name: '1 of 3 done. View your plan' })
  await user.click(chip)
  expect(window.location.search).toBe('?plan')
  expect(screen.getByRole('dialog')).toBeInTheDocument()
  resetProgress()
})

test('From your coach says no note has come; Your progress shows three parts; In detail ends with Achievements', async () => {
  resetProgress()
  setRole(IB)
  window.history.replaceState(null, '', '/home')
  render(<Home />)
  const coach = within(screen.getByRole('region', { name: 'From your coach' }))
  expect(coach.getByText('No note from your coach yet')).toBeInTheDocument()
  expect(coach.queryByRole('button')).not.toBeInTheDocument()
  const parts = within(screen.getByRole('region', { name: 'Your progress' }))
  expect(parts.getAllByRole('img').map((x) => x.getAttribute('aria-label'))).toEqual([
    'Technical, 0% done',
    'Behavioral, 0% done',
    'Mocks, 0% done',
  ])
  const detail = screen.getByRole('region', { name: 'In detail' })
  expect(await within(detail).findByRole('region', { name: 'Achievements' })).toBeInTheDocument()
})

test("In detail's cards are drawn after Home's first screen, not with it", () => {
  setRole(IB)
  window.history.replaceState(null, '', '/home')
  const seen = new MutationObserver(() => {})
  seen.observe(document.body, { childList: true, subtree: true })
  render(<Home />)
  const detail = screen.getByRole('region', { name: 'In detail' })
  // Drawn with the first screen, they would arrive inside Home's one insertion
  const later = seen.takeRecords().filter((r) => r.target.parentElement === detail)
  expect(later.flatMap((r) => [...r.addedNodes])).toContain(
    within(detail).getByRole('region', { name: 'By topic' }),
  )
  seen.disconnect()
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
