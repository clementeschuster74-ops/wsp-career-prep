import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { CommandCenter } from './CommandCenter'

const now = new Date().toISOString()
const today = now.slice(0, 10)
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
    },
  ],
}
const student = {
  visitor: 'c0ffee00-0000-4000-8000-000000000002',
  firstSeen: `${today}T10:00:00.000Z`,
  lastSeen: now,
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
    },
  ],
  concepts: [],
  mocks: [{ at: now, average: 72 }],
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
  localStorage.setItem('wsp-owner-key', 'synthetic-owner')
  const fetch = vi.fn(async () => Response.json(summary))
  vi.stubGlobal('fetch', fetch)
  const user = userEvent.setup()
  render(<CommandCenter />)
  expect(await screen.findByText('1h 30m')).toBeInTheDocument() // Active time
  expect(fetch.mock.calls[0]).toEqual([
    '/api/owner/summary?days=30',
    expect.objectContaining({ headers: { 'X-WSP-Owner': 'synthetic-owner' } }),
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
})

test('one student: time and scores per question, weak topics, and the key points they miss', async () => {
  const fetch = vi.fn(async (url: string) =>
    Response.json(url.startsWith('/api/owner/visitor') ? student : summary),
  )
  vi.stubGlobal('fetch', fetch)
  const user = userEvent.setup()
  render(<CommandCenter />)
  await user.click((await screen.findAllByRole('button', { name: 'Student c0ffee' }))[0])
  expect(await screen.findByRole('heading', { name: 'Student c0ffee' })).toBeInTheDocument()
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
  expect(screen.getByText('Drilled ACC-3: Almost There (9/10)')).toBeInTheDocument()

  await user.click(screen.getByRole('button', { name: 'All students' }))
  expect(await screen.findByRole('heading', { name: 'Command center' })).toBeInTheDocument()
})

test('asks for the owner key when hosted, and says plainly when no database is connected', async () => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => new Response(null, { status: 403 })),
  )
  const user = userEvent.setup()
  render(<CommandCenter />)
  await user.type(await screen.findByLabelText('Owner key'), 'synthetic-owner')
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => new Response(null, { status: 503 })),
  )
  await user.click(screen.getByRole('button', { name: 'Show usage' }))
  expect(localStorage.getItem('wsp-owner-key')).toBe('synthetic-owner')
  expect(await screen.findByText(/No database is connected/)).toBeInTheDocument()
})
