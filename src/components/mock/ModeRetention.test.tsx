import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { DEFAULT_SETUP, startMock } from '@/data/mock'
import { mockById, resetProgress, saveMock } from '@/data/progress'
import { InterviewRunner } from './InterviewRunner'

beforeEach(() => resetProgress())

test('unrelated sidebar navigation retains the entire unfinished mock setup', async () => {
  window.history.replaceState(null, '', '/mock-interviews/new')
  const user = userEvent.setup()
  render(<App />)
  await user.click(await screen.findByRole('button', { name: /Technical-Heavy/ }))
  const draft = screen.getByRole('textbox', { name: 'Message the coordinator' })
  await user.type(draft, 'Keep this while checking progress')
  await user.click(screen.getByRole('button', { name: 'Report Card' }))
  await screen.findByRole('heading', { name: 'Report Card' })
  expect(screen.queryByRole('button', { name: 'Ask Coach' })).not.toBeInTheDocument()
  await user.keyboard('2')
  await user.click(screen.getByRole('button', { name: 'AI Coach' }))
  expect(screen.getByRole('textbox', { name: 'Message the coordinator' })).toBe(draft)
  expect(draft).toHaveValue('Keep this while checking progress')
  expect(screen.getByRole('dialog', { name: 'How challenging should I make it?' })).toBeVisible()
})

test('switching modes preserves setup choices and draft without hidden keyboard shortcuts', async () => {
  window.history.replaceState(null, '', '/mock-interviews/new')
  const user = userEvent.setup()
  render(<App />)
  await user.click(await screen.findByRole('button', { name: /Technical-Heavy/ }))
  const draft = screen.getByRole('textbox', { name: 'Message the coordinator' })
  await user.type(draft, 'Keep this setup draft')
  await user.click(screen.getByRole('button', { name: 'Ask Coach' }))
  await user.keyboard('2')
  expect(screen.queryByRole('textbox', { name: 'Message the coordinator' })).not.toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'Mock Interview' }))
  expect(screen.getByRole('textbox', { name: 'Message the coordinator' })).toBe(draft)
  expect(draft).toHaveValue('Keep this setup draft')
  expect(screen.getByRole('dialog', { name: 'How challenging should I make it?' })).toBeVisible()
  expect(
    within(screen.getByRole('region', { name: 'Set up a mock interview' })).getByText(
      'Technical-Heavy',
    ),
  ).toBeInTheDocument()
})

test('sidebar returns to Ask Coach and the Mock Interview mode opens its home', async () => {
  window.history.replaceState(null, '', '/coach')
  const user = userEvent.setup()
  render(<App />)
  await user.click(
    within(screen.getByRole('navigation', { name: 'Main' })).getByRole('button', {
      name: 'Report Card',
    }),
  )
  await screen.findByRole('heading', { name: 'Report Card' })
  await user.click(
    within(screen.getByRole('navigation', { name: 'Main' })).getByRole('button', {
      name: 'AI Coach',
    }),
  )
  expect(window.location.pathname).toBe('/coach')
  expect(screen.getByRole('navigation', { name: 'AI Coach modes' })).toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'Mock Interview' }))
  expect(window.location.pathname).toBe('/mock-interviews')
  await user.click(await screen.findByRole('button', { name: 'Start a Mock Interview' }))
  expect(window.location.pathname).toBe('/mock-interviews/new')
})

test('Mock Interview mode returns to the library and its start action opens setup', async () => {
  window.history.replaceState(null, '', '/mock-interviews')
  const user = userEvent.setup()
  render(<App />)
  await user.click(screen.getByRole('button', { name: 'Ask Coach' }))
  await user.click(screen.getByRole('button', { name: 'Mock Interview' }))
  expect(window.location.pathname).toBe('/mock-interviews')
  await user.click(await screen.findByRole('button', { name: 'Start a Mock Interview' }))
  expect(window.location.pathname).toBe('/mock-interviews/new')
  expect(await screen.findByRole('textbox', { name: 'Message the coordinator' })).toBeInTheDocument()
})

test('pending setup can resolve while Chat is active without starting an interview or stealing the route', async () => {
  let resolve!: (value: unknown) => void
  vi.stubGlobal(
    'fetch',
    vi.fn(
      () =>
        new Promise((done) => {
          resolve = done
        }),
    ),
  )
  window.history.replaceState(null, '', '/mock-interviews/new')
  const user = userEvent.setup()
  render(<App />)
  await user.type(
    await screen.findByRole('textbox', { name: 'Message the coordinator' }),
    'Start a technical interview{Enter}',
  )
  await user.click(screen.getByRole('button', { name: 'Ask Coach' }))
  await act(async () =>
    resolve({
      ok: true,
      json: async () => ({
        role: 'unchanged',
        mix: 'technical',
        topics_changed: false,
        topics: [],
        difficulty: 'adaptive',
        length: 'unchanged',
        source: 'unchanged',
        start: true,
        reply: 'Ready.',
        note: '',
      }),
    }),
  )
  expect(window.location.pathname).toBe('/coach')
  await user.click(screen.getByRole('button', { name: 'Mock Interview' }))
  expect(screen.getByRole('dialog', { name: 'Ready to begin?' })).toBeVisible()
})

test('pending scoring stays single, cannot be ended concurrently and does not steal focus while inactive', async () => {
  let resolve!: (value: unknown) => void
  let points: string[] = []
  const fetch = vi.fn((_url, init) => {
    const body = JSON.parse(init.body)
    points = body.question.keyPoints.filter((p: string) => !/^Watch out:/.test(p)).map(() => 'hit')
    return new Promise((done) => {
      resolve = done
    })
  })
  vi.stubGlobal('fetch', fetch)
  const mock = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
    'Investment Banking',
    { drills: {}, starred: {} },
  )
  saveMock(mock)
  const props = { id: mock.id, onExit: () => {}, onNew: () => {} }
  const user = userEvent.setup()
  const root = render(
    <>
      <button>Chat focus</button>
      <InterviewRunner {...props} />
    </>,
  )
  await user.type(screen.getByRole('textbox', { name: 'Your answer' }), 'Submitted once{Enter}')
  expect(screen.getByRole('button', { name: 'End interview' })).toBeDisabled()
  root.rerender(
    <>
      <button>Chat focus</button>
      <InterviewRunner {...props} active={false} />
    </>,
  )
  await user.click(screen.getByRole('button', { name: 'Chat focus' }))
  fireEvent.keyDown(screen.getByRole('textbox', { name: 'Your answer' }), { key: 'Enter' })
  await act(async () =>
    resolve({
      ok: true,
      json: async () => ({ results: points, reply: 'Next question.', follow_up: '', takeaway: '' }),
    }),
  )
  await waitFor(() => expect(mockById(mock.id)?.rounds[0].answers).toHaveLength(1))
  expect(fetch).toHaveBeenCalledTimes(1)
  expect(screen.getByRole('button', { name: 'Chat focus' })).toHaveFocus()
  root.rerender(
    <>
      <button>Chat focus</button>
      <InterviewRunner {...props} />
    </>,
  )
  await user.type(screen.getByRole('textbox', { name: 'Your answer' }), 'An unfinished answer')
  root.rerender(
    <>
      <button>Chat focus</button>
      <InterviewRunner {...props} active={false} />
    </>,
  )
  root.rerender(
    <>
      <button>Chat focus</button>
      <InterviewRunner {...props} />
    </>,
  )
  expect(screen.getByRole('textbox', { name: 'Your answer' })).toHaveValue('An unfinished answer')
})
