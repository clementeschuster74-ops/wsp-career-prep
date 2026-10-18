import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { CommandCenter } from './CommandCenter'

const today = new Date().toISOString().slice(0, 10)
const summary = {
  days: 30,
  since: '2026-01-01',
  totals: {
    students: 2,
    newStudents: 1,
    returning: 1,
    activeSeconds: 5400,
    questions: 3,
    drills: 4,
    aiMessages: 9,
    mocks: 1,
  },
  journey: [
    { step: 'Opened a question', students: 2 },
    { step: 'Drilled a question', students: 1 },
  ],
  daily: [
    { day: '2026-10-16', students: 1, seconds: 1800 },
    { day: today, students: 2, seconds: 3600 },
  ],
  pages: [{ page: 'question-bank', seconds: 4000, views: 6, students: 2 }],
  questions: [
    {
      target: 'ACC-3',
      seconds: 600,
      views: 4,
      students: 2,
      reveals: 3,
      drills: 2,
      bands: { Shaky: 1, 'Almost There': 0, 'Nailed It': 1 },
      markedWeak: 1,
    },
  ],
  bands: { Shaky: 1, 'Almost There': 2, 'Nailed It': 1 },
  students: [
    {
      visitor: 'c0ffee00-0000-4000-8000-000000000002',
      firstSeen: `${today}T10:00:00.000Z`,
      lastSeen: new Date().toISOString(),
      days: 2,
      seconds: 3000,
      questions: 3,
      drills: 4,
    },
  ],
  reports: [
    {
      receivedAt: new Date().toISOString(),
      id: 'r-00000001',
      type: 'app',
      target: '/progress',
      reason: 'suggestion',
      details: 'A timer would help',
      pseudonym: 'c0ffee00-0000-4000-8000-000000000002',
    },
  ],
}
const activity = {
  events: [
    {
      at: new Date().toISOString(),
      name: 'drill',
      page: 'question-bank',
      target: 'ACC-3',
      value: null,
      detail: 'Nailed It',
    },
  ],
  reports: [],
}

afterEach(() => {
  vi.unstubAllGlobals()
  localStorage.clear()
})

test('usage, questions, students and feedback, with one student’s activity on demand', async () => {
  localStorage.setItem('wsp-owner-key', 'synthetic-owner')
  const fetch = vi.fn(async (url: string) =>
    Response.json(url.startsWith('/api/owner/visitor') ? activity : summary),
  )
  vi.stubGlobal('fetch', fetch)
  const user = userEvent.setup()
  render(<CommandCenter />)
  expect(await screen.findByText('1h 30m')).toBeInTheDocument() // Active time
  expect(fetch.mock.calls[0]).toEqual([
    '/api/owner/summary?days=30',
    expect.objectContaining({ headers: { 'X-WSP-Owner': 'synthetic-owner' } }),
  ])
  expect(screen.getByRole('link', { name: 'ACC-3' })).toHaveAttribute('href', '/questions/ACC-3')
  expect(screen.getByText('A timer would help')).toBeInTheDocument()
  expect(
    screen.getByRole('img', { name: '1 Shaky, 2 Almost There, 1 Nailed It' }),
  ).toBeInTheDocument()

  await user.click(screen.getByRole('tab', { name: '7 days' }))
  expect(fetch).toHaveBeenLastCalledWith('/api/owner/summary?days=7', expect.anything())

  await user.click(screen.getAllByRole('button', { name: 'Student c0ffee' })[0])
  const drawer = await screen.findByRole('dialog', { name: 'Student c0ffee activity' })
  expect(await within(drawer).findByText('Drilled ACC-3: Nailed It')).toBeInTheDocument()
})

test('asks for the owner key when hosted, and says plainly when no database is connected', async () => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => new Response(null, { status: 403 })),
  )
  const user = userEvent.setup()
  const { unmount } = render(<CommandCenter />)
  await user.type(await screen.findByLabelText('Owner key'), 'synthetic-owner')
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => new Response(null, { status: 503 })),
  )
  await user.click(screen.getByRole('button', { name: 'Show usage' }))
  expect(localStorage.getItem('wsp-owner-key')).toBe('synthetic-owner')
  expect(await screen.findByText(/No database is connected/)).toBeInTheDocument()
  unmount()
})
