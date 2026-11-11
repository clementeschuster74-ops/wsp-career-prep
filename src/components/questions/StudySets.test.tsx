import { act, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { resetProgress, saveSet, setsByDate, useProgress } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { readQuestionView } from '@/lib/routes'
import { renderHook } from '@testing-library/react'
import { AddToSetDialog, StudySets } from './StudySets'

const id = (n: string) => questionByNumber(n)!.id
const sets = () => setsByDate(renderHook(() => useProgress()).result.current)

beforeEach(() => resetProgress())

test('Add to set: a new set starts with the question; the boxes add and take it out', async () => {
  const user = userEvent.setup()
  const other = saveSet({ name: 'Tonight', items: [id('ACC-2')] })
  render(<AddToSetDialog question={questionByNumber('ACC-5')!} onClose={() => {}} />)
  await user.type(screen.getByRole('textbox', { name: 'New set' }), 'Superday')
  await user.click(screen.getByRole('button', { name: 'Add' }))
  const made = sets().find((s) => s.name === 'Superday')!
  expect(made.items).toEqual([id('ACC-5')])
  expect(screen.getByRole('checkbox', { name: /Superday/ })).toBeChecked()

  const tonight = screen.getByRole('checkbox', { name: /Tonight/ })
  expect(tonight).not.toBeChecked()
  await user.click(tonight)
  expect(sets().find((s) => s.id === other.id)!.items).toEqual([id('ACC-2'), id('ACC-5')])
  await user.click(tonight)
  expect(sets().find((s) => s.id === other.id)!.items).toEqual([id('ACC-2')])
})

test('a set lists and steps through its questions in its own order', async () => {
  const user = userEvent.setup()
  const set = saveSet({ name: 'Mixed', items: [id('VAL-3'), id('ACC-1'), id('ACC-6')] })
  window.history.replaceState(null, '', `/questions?list=set&set=${set.id}`)
  expect(readQuestionView(new URLSearchParams(window.location.search)).set).toBe(set.id)
  render(<App />)
  const list = await screen.findByRole('list', { name: 'Mixed' })
  expect(
    within(list)
      .getAllByRole('listitem')
      .map((li) => li.textContent?.match(/^[A-Z]+-\d+/)?.[0]),
  ).toEqual(['VAL-3', 'ACC-1', 'ACC-6'])

  await user.click(screen.getByRole('button', { name: 'Practice in order' }))
  expect(window.location.pathname).toBe('/questions/VAL-3')
  expect(await screen.findByText('1 of 3')).toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: /^Next question/ }))
  expect(window.location.pathname).toBe('/questions/ACC-1')
  expect(window.location.search).toBe(`?list=set&set=${set.id}`)
  expect(screen.getByText('2 of 3')).toBeInTheDocument()
})

test('Mock interview opens the coordinator on the set’s questions, in the set’s order', async () => {
  const user = userEvent.setup()
  const set = saveSet({ name: 'Valuation drills', items: [id('VAL-3'), id('ACC-1')] })
  window.history.replaceState(null, '', `/questions?list=set&set=${set.id}`)
  render(<StudySets setId={set.id} />)
  await user.click(screen.getByRole('button', { name: 'Mock interview' }))
  const url = new URL(window.location.href)
  expect(url.pathname).toBe('/mock-interviews/new')
  expect(url.searchParams.get('name')).toBe('Valuation drills')
  expect(url.searchParams.get('q')).toBe('VAL-3,ACC-1')
})

test('a set with no questions has no Mock interview', () => {
  const set = saveSet({ name: 'Empty' })
  render(<StudySets setId={set.id} />)
  expect(screen.queryByRole('button', { name: 'Mock interview' })).not.toBeInTheDocument()
})

test('a set renames, and deletes only after confirming', async () => {
  const user = userEvent.setup()
  const set = saveSet({ name: 'Old name', items: [id('ACC-1')] })
  window.history.replaceState(null, '', `/questions?list=set&set=${set.id}`)
  render(<StudySets setId={set.id} />)
  await user.click(screen.getByRole('button', { name: 'Set actions' }))
  await user.click(screen.getByRole('menuitem', { name: 'Rename…' }))
  const name = screen.getByRole('textbox', { name: 'Name' })
  await user.clear(name)
  await user.type(name, 'New name{Enter}')
  expect(screen.getByRole('heading', { name: 'New name' })).toBeInTheDocument()

  await user.click(screen.getByRole('button', { name: 'Set actions' }))
  await user.click(screen.getByRole('menuitem', { name: 'Delete…' }))
  await user.click(screen.getByRole('button', { name: 'Cancel' }))
  expect(sets()).toHaveLength(1)
  await user.click(screen.getByRole('button', { name: 'Set actions' }))
  await user.click(screen.getByRole('menuitem', { name: 'Delete…' }))
  await user.click(screen.getByRole('button', { name: 'Delete' }))
  expect(sets()).toHaveLength(0)
  expect(window.location.search).toBe('?list=sets')
})

test('no sets yet: the two ways to make one, by hand and with AI, and no sentence about them', async () => {
  const user = userEvent.setup()
  render(<StudySets setId="" />)
  expect(screen.getByText(/No study sets yet/)).toBeInTheDocument()
  expect(screen.queryByText(/practiced in order/)).not.toBeInTheDocument()
  expect(screen.getAllByRole('button').map((b) => b.textContent)).toEqual([
    'New set',
    'Make a set with AI',
  ])
  // The manual path makes the set and opens it
  await user.click(screen.getByRole('button', { name: 'New set' }))
  await user.type(screen.getByRole('textbox', { name: 'Name' }), 'Before Friday{Enter}')
  expect(sets().map((s) => s.name)).toEqual(['Before Friday'])
  expect(window.location.search).toBe(`?list=set&set=${sets()[0].id}`)
})

test('a set’s meta is a checklist icon and a count, with the Coach’s mark when it made the set, no date', () => {
  saveSet({ name: 'By hand', items: [id('ACC-1'), id('ACC-2')] })
  saveSet({ name: 'By the Coach', items: [id('ACC-5')], by: 'ai' })
  render(<StudySets setId="" />)
  const row = (name: string) =>
    within(screen.getByRole('button', { name: new RegExp(name) }).closest('li')!)
  // Numbers beside an icon; the words are hidden text and tooltips
  expect(row('By hand').getByText('2')).toBeInTheDocument()
  expect(
    row('By hand').getByText('questions', { exact: false, selector: '.sr-only' }),
  ).toBeInTheDocument()
  expect(row('By hand').queryByText('Made by the Coach', { selector: '.sr-only' })).toBeNull()
  expect(
    row('By the Coach').getByText('Made by the Coach', { selector: '.sr-only' }),
  ).toBeInTheDocument()
  // No date and no middots
  expect(screen.getByRole('list', { name: 'Your sets' })).not.toHaveTextContent(/·|today|ago/i)
})

const askCoach = async (user: ReturnType<typeof userEvent.setup>) => {
  render(<StudySets setId="" />)
  await user.click(screen.getByRole('button', { name: 'Make a set with AI' }))
  await user.type(screen.getByRole('textbox', { name: /What do you want/ }), '  LBO basics ')
  await user.selectOptions(screen.getByRole('combobox', { name: 'Mix' }), 'Full interview')
  await user.click(screen.getByRole('button', { name: 'Make set' }))
}

test('Make a set with AI saves the Coach’s set, in its order, mapped to the bank’s ids', async () => {
  const user = userEvent.setup()
  const fetch = vi.fn(async () =>
    Response.json({
      schemaVersion: 1,
      title: 'LBO basics',
      questionIds: ['LBO-2', 'ACC-1'],
      expandedBeyondDirectMatches: false,
      expansionSummary: null,
    }),
  )
  vi.stubGlobal('fetch', fetch)
  await askCoach(user)
  await waitFor(() => expect(sets()).toHaveLength(1))
  expect(sets()[0]).toMatchObject({
    name: 'LBO basics',
    items: [id('LBO-2'), id('ACC-1')],
    by: 'ai',
  })
  expect(window.location.search).toBe(`?list=set&set=${sets()[0].id}`)
  const [url, init] = fetch.mock.calls[0] as unknown as [string, RequestInit]
  expect(url).toBe('/coach-api/study-playlists/generate')
  expect(JSON.parse(init.body as string)).toMatchObject({
    schemaVersion: 1,
    description: 'LBO basics',
    count: 10,
    shape: { kind: 'full-interview' },
    catalogVersion: expect.stringMatching(/^sha256:[0-9a-f]{64}$/),
    requestId: expect.stringMatching(/^[0-9a-f-]{36}$/),
  })
  vi.unstubAllGlobals()
})

test('Make a set with AI says plainly when the Coach can’t be reached or is off, and saves nothing', async () => {
  const user = userEvent.setup()
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => {
      throw new TypeError('Failed to fetch')
    }),
  )
  await askCoach(user)
  expect(await screen.findByRole('alert')).toHaveTextContent(/Couldn’t reach the Coach/)
  expect(screen.getByRole('button', { name: 'Make set' })).toBeInTheDocument()
  expect(sets()).toHaveLength(0)

  vi.stubGlobal(
    'fetch',
    vi.fn(async () =>
      Response.json({ schemaVersion: 1, status: 'failed', code: 'unavailable' }, { status: 503 }),
    ),
  )
  await user.click(screen.getByRole('button', { name: 'Make set' }))
  await waitFor(() =>
    expect(screen.getByRole('alert')).toHaveTextContent(/AI isn’t available right now/),
  )
  expect(sets()).toHaveLength(0)
  vi.unstubAllGlobals()
})

test('Make a set with AI saves nothing when progress is reset while the Coach is answering', async () => {
  const user = userEvent.setup()
  let answer!: (r: Response) => void
  vi.stubGlobal(
    'fetch',
    vi.fn(() => new Promise<Response>((resolve) => (answer = resolve))),
  )
  await askCoach(user)
  await waitFor(() => expect(answer).toBeDefined())
  act(() => resetProgress())
  answer(
    Response.json({
      schemaVersion: 1,
      title: 'LBO basics',
      questionIds: ['LBO-2', 'ACC-1'],
      expandedBeyondDirectMatches: false,
      expansionSummary: null,
    }),
  )
  await waitFor(() =>
    expect(screen.queryByRole('button', { name: 'Make set' })).not.toBeInTheDocument(),
  )
  expect(sets()).toHaveLength(0)
  vi.unstubAllGlobals()
})
