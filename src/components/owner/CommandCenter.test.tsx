import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { CommandCenter } from './CommandCenter'

const now = new Date().toISOString()
const today = now.slice(0, 10)
const daysFromNow = (days: number) => new Date(Date.now() + days * 86_400_000).toISOString()
const bands = (shaky: number, almost: number, nailed: number) => ({
  Shaky: shaky,
  'Almost There': almost,
  'Nailed It': nailed,
})
const summary = {
  days: 30,
  since: '2026-01-01',
  role: null,
  roles: [
    { role: 'Investment Banking', students: 1 },
    { role: 'Private Equity', students: 1 },
  ],
  totals: {
    students: 2,
    newStudents: 1,
    returning: 1,
    activeSeconds: 5400,
    questions: 3,
    drills: 4,
    aiMessages: 9,
    mocks: 1,
    averageScore: 6.5,
  },
  journey: [
    { step: 'Opened a question', students: 2 },
    { step: 'Drilled a question', students: 1 },
  ],
  daily: [
    { day: '2026-10-16', students: 1, seconds: 1800 },
    { day: today, students: 2, seconds: 3600 },
  ],
  hours: [{ weekday: 1, hour: 14, seconds: 1500 }],
  pages: [{ page: 'question-bank', seconds: 4000, views: 6, students: 2 }],
  questions: [
    {
      target: 'ACC-3',
      seconds: 600,
      views: 4,
      students: 2,
      reveals: 3,
      drills: 2,
      averageScore: 5,
      bands: bands(1, 0, 1),
      markedWeak: 1,
      learning: {
        students: 2,
        firstScore: { value: 4, n: 2 },
        pointsHit: { value: 0.5, n: 2 },
        toNailedIt: { value: 1.5, n: 1 },
        discrimination: { value: null, n: 2 },
      },
    },
    {
      target: 'VAL-7',
      seconds: 300,
      views: 2,
      students: 18,
      reveals: 0,
      drills: 36,
      averageScore: 7,
      bands: bands(4, 20, 12),
      markedWeak: 0,
      learning: {
        students: 18,
        firstScore: { value: 6.8, n: 18 },
        pointsHit: { value: 0.72, n: 18 },
        toNailedIt: { value: 2.4, n: 9 },
        discrimination: { value: -0.12, n: 16 },
      },
    },
  ],
  bands: bands(1, 2, 1),
  students: [
    {
      visitor: 'c0ffee00-0000-4000-8000-000000000002',
      firstSeen: `${today}T10:00:00.000Z`,
      lastSeen: now,
      days: 2,
      seconds: 3000,
      questions: 3,
      drills: 4,
      averageScore: 6.3,
      role: 'Private Equity',
      device: 'phone',
      name: 'Ada Lovelace',
      atRisk: [],
    },
    {
      visitor: 'feed0000-0000-4000-8000-000000000003',
      firstSeen: daysFromNow(-20),
      lastSeen: daysFromNow(-9),
      days: 2,
      seconds: 600,
      questions: 1,
      drills: 2,
      averageScore: 5,
      role: 'Investment Banking',
      device: 'desktop',
      name: 'Grace Hopper',
      atRisk: ['Last seen 9 days ago', 'Active on 1 of the last 14 days'],
    },
  ],
  reports: [
    {
      receivedAt: now,
      id: 'r-00000001',
      type: 'app',
      target: '/progress',
      reason: 'suggestion',
      details: 'A timer would help',
      pseudonym: 'c0ffee00-0000-4000-8000-000000000002',
      name: 'Ada Lovelace',
    },
  ],
}
const student = {
  visitor: 'c0ffee00-0000-4000-8000-000000000002',
  name: 'Ada Lovelace',
  changedAt: null,
  firstSeen: `${today}T10:00:00.000Z`,
  lastSeen: now,
  atRisk: ['Scores falling: Shaky over the last 5 drills, from Almost There over the 5 before'],
  role: 'Private Equity',
  device: 'phone',
  totals: {
    activeSeconds: 3000,
    days: 2,
    questions: 1,
    drills: 3,
    averageScore: 6.3,
    mocks: 1,
    mockAverage: 72,
    sessionsStarted: 1,
    sessionsFinished: 0,
  },
  daily: [{ day: today, seconds: 3000 }],
  questions: [
    {
      target: 'ACC-3',
      seconds: 600,
      views: 4,
      reveals: 2,
      drills: 3,
      averageScore: 6.3,
      firstScore: 4,
      latestScore: 9,
      bestScore: 9,
      latestBand: 'Almost There',
      bands: bands(1, 2, 0),
      missed: [0, 0, 2, 0],
      partial: [0, 1, 0, 0],
      marks: ['weak'],
      review: { at: daysFromNow(-9.5), interval: 6, easiness: 2.6, dueAt: daysFromNow(-3.5) },
    },
    {
      target: 'VAL-7',
      seconds: 60,
      views: 1,
      reveals: 0,
      drills: 1,
      averageScore: 10,
      firstScore: 10,
      latestScore: 10,
      bestScore: 10,
      latestBand: 'Nailed It',
      bands: bands(0, 0, 1),
      missed: [],
      partial: [],
      marks: [],
      review: { at: now, interval: 1, easiness: 2.6, dueAt: daysFromNow(1) },
    },
  ],
  concepts: [],
  mocks: [{ at: now, average: 72 }],
  changes: [],
  events: [
    {
      at: now,
      name: 'drill',
      page: 'question-bank',
      target: 'ACC-3',
      value: 9,
      detail: 'Almost There',
      label: null,
    },
  ],
  reports: [],
}

afterEach(() => {
  vi.unstubAllGlobals()
  localStorage.clear()
  window.history.replaceState(null, '', '/')
})

test('usage and results for everyone, narrowed by role', async () => {
  const fetch = vi.fn(async () => Response.json(summary))
  vi.stubGlobal('fetch', fetch)
  const user = userEvent.setup()
  render(<CommandCenter />)
  expect(await screen.findByText('1h 30m')).toBeInTheDocument() // Active time
  expect(fetch.mock.calls[0]).toEqual([
    '/api/owner/summary?days=30',
    expect.objectContaining({ credentials: 'same-origin' }),
  ])
  expect(screen.getByText('6.5/10')).toBeInTheDocument() // Average drill score
  const questions = screen.getByRole('heading', { name: 'Questions' }).closest('section')!
  expect(within(questions).getByRole('link', { name: 'ACC-3' })).toHaveAttribute(
    'href',
    '/questions/ACC-3',
  )
  // The question's own wording, and its topic, from the app's data
  expect(await within(questions).findByText(/What is accrual accounting/)).toBeInTheDocument()
  expect(screen.getByText('A timer would help')).toBeInTheDocument()
  // Each question's learning metrics, each with its n; discrimination only once there's enough.
  const acc = within(questions).getByRole('link', { name: 'ACC-3' }).closest('tr')!
  expect(acc).toHaveTextContent(/4\.0\/10n = 2.*50%n = 2.*1\.5n = 1 of 2.*—/)
  const val = within(questions).getByRole('link', { name: 'VAL-7' }).closest('tr')!
  expect(val).toHaveTextContent(/−0\.12n = 16/)
  // The average drill score sits with how many drills it's from
  const drills = screen.getByRole('heading', { name: 'Drill results' }).closest('section')!
  expect(drills).toHaveTextContent(/4 drills.*Average score6\.5\/10/)

  // Students at risk, with plain reasons.
  const students = screen.getByRole('heading', { name: 'Students' }).closest('section')!
  await user.click(within(students).getByRole('tab', { name: 'At risk (1)' }))
  expect(within(students).queryByRole('button', { name: 'Ada Lovelace' })).not.toBeInTheDocument()
  expect(
    within(students).getByText('At risk: Last seen 9 days ago · Active on 1 of the last 14 days'),
  ).toBeInTheDocument()

  await user.selectOptions(screen.getByLabelText('Role'), 'Private Equity')
  expect(fetch).toHaveBeenLastCalledWith(
    '/api/owner/summary?days=30&role=Private+Equity',
    expect.anything(),
  )
  await user.click(screen.getByRole('tab', { name: '7 days' }))
  expect(fetch).toHaveBeenLastCalledWith(
    '/api/owner/summary?days=7&role=Private+Equity',
    expect.anything(),
  )
  // Choosing the range already shown loads nothing again.
  const calls = fetch.mock.calls.length
  await user.click(screen.getByRole('tab', { name: '7 days' }))
  expect(fetch).toHaveBeenCalledTimes(calls)
})

test('one student by name: time and scores per question, weak topics, and the key points they miss', async () => {
  const fetch = vi.fn(async (url: string) =>
    Response.json(url.startsWith('/api/owner/visitor') ? student : summary),
  )
  vi.stubGlobal('fetch', fetch)
  const user = userEvent.setup()
  render(<CommandCenter />)
  await user.click((await screen.findAllByRole('button', { name: 'Ada Lovelace' }))[0])
  expect(await screen.findByRole('heading', { name: 'Ada Lovelace' })).toBeInTheDocument()
  expect(window.location.search).toBe('?student=c0ffee00-0000-4000-8000-000000000002')
  expect(screen.getByText(/Private Equity · on a phone/)).toBeInTheDocument()
  // ACC-3's third key point is the gap
  const gaps = (await screen.findByRole('heading', { name: 'Key points they miss' })).closest(
    'section',
  )!
  expect(
    within(gaps).getByText('Matches revenue with the costs of generating it'),
  ).toBeInTheDocument()
  expect(within(gaps).getByText('missed in 2 of 3')).toBeInTheDocument()
  // Accounting averages 6.3, so it needs work
  const needs = screen.getByRole('heading', { name: 'Needs work' }).closest('section')!
  expect(within(needs).getByText('Accounting')).toBeInTheDocument()
  expect(screen.getByText('4 → 9')).toBeInTheDocument()
  expect(screen.getByText(/^Scores falling: Shaky over the last 5 drills/)).toBeInTheDocument()
  // ACC-3 came due (SM-2) three and a half days ago; VAL-7 isn't due until tomorrow.
  const due = screen.getByRole('heading', { name: 'Due for review' }).closest('section')!
  expect(within(due).getByText('1 of 2 drilled questions')).toBeInTheDocument()
  expect(within(due).getByRole('link', { name: 'ACC-3' }).closest('tr')).toHaveTextContent(
    /6 days3 days overdue$/,
  )
  expect(within(due).queryByRole('link', { name: 'VAL-7' })).not.toBeInTheDocument()
  expect(screen.getByText('Drilled ACC-3: Almost There (9/10)')).toBeInTheDocument()

  await user.click(screen.getByRole('button', { name: 'All students' }))
  expect(await screen.findByRole('heading', { name: 'Command center' })).toBeInTheDocument()
})

test('the owner changes a student’s name and role', async () => {
  window.history.replaceState(null, '', '/command-center?student=' + student.visitor)
  const fetch = vi.fn(async (url: string, init?: RequestInit) =>
    init?.method === 'POST'
      ? Response.json({ status: 'saved' })
      : Response.json(url.startsWith('/api/owner/visitor') ? student : summary),
  )
  vi.stubGlobal('fetch', fetch)
  const user = userEvent.setup()
  render(<CommandCenter />)
  await user.click(await screen.findByRole('button', { name: 'Edit name and role' }))
  await user.clear(screen.getByLabelText('Name'))
  await user.type(screen.getByLabelText('Name'), '  Ada   L. ')
  await user.selectOptions(screen.getByLabelText('Role'), 'Sales & Trading')
  await user.click(screen.getByRole('button', { name: 'Save' }))
  expect(await screen.findByRole('status')).toHaveTextContent(/takes the change the next time/)
  const post = fetch.mock.calls.find(([, init]) => init?.method === 'POST')!
  expect(post[0]).toBe('/api/owner/student')
  expect(JSON.parse(post[1]!.body as string)).toEqual({
    visitor: student.visitor,
    name: 'Ada L.',
    role: 'Sales & Trading',
  })
})

test('asks for the password when hosted, says why it failed, and plainly when no database is connected', async () => {
  const fetch = vi.fn(async (url: string, init?: RequestInit) =>
    url === '/api/owner/sign-in'
      ? new Response(null, {
          status: JSON.parse(init!.body as string).password === 'right password' ? 200 : 401,
        })
      : new Response(null, { status: localStorage.getItem('wsp-owner') ? 503 : 403 }),
  )
  vi.stubGlobal('fetch', fetch)
  const user = userEvent.setup()
  render(<CommandCenter />)
  expect(await screen.findByRole('heading', { name: 'Sign in' })).toBeInTheDocument()
  expect(screen.queryByText('Command center')).not.toBeInTheDocument()
  await user.type(screen.getByLabelText('Password'), 'wrong')
  await user.click(screen.getByRole('button', { name: 'Sign in' }))
  expect(await screen.findByRole('alert')).toHaveTextContent('That password isn’t right.')
  expect(screen.getByLabelText('Password')).toHaveAttribute('aria-invalid', 'true')
  await user.clear(screen.getByLabelText('Password'))
  await user.type(screen.getByLabelText('Password'), 'right password')
  await user.click(screen.getByRole('button', { name: 'Sign in' }))
  expect(await screen.findByText(/No database is connected/)).toBeInTheDocument()
  expect(localStorage.getItem('wsp-owner')).toBe('1') // This browser no longer counts as a student.
})
