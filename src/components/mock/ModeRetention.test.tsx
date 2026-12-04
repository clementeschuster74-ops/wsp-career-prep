import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { DEFAULT_SETUP } from '@/data/mock'
import { startMock } from '@/data/mockRun'
import { mockById, resetProgress, saveMock } from '@/data/progress'
import { openMockSetup } from '@/lib/coachMode'
import { navigate } from '@/lib/router'
import { InterviewRunner } from './InterviewRunner'

beforeEach(() => resetProgress())

test('an unfinished mock setup is kept while elsewhere, and comes back when setup reopens', async () => {
  window.history.replaceState(null, '', '/mock-interviews/new')
  const user = userEvent.setup()
  render(<App />)
  await user.click(await screen.findByRole('button', { name: /Technical-heavy/ }))
  const draft = screen.getByRole('textbox', { name: 'Message the coordinator' })
  await user.type(draft, 'Keep this while checking progress')
  await user.click(screen.getByRole('button', { name: 'Home' }))
  await screen.findByRole('heading', { name: /^Welcome/ })
  // The hidden setup ignores its number-key shortcuts
  await user.keyboard('2')
  // AI Coach opens its start screen; starting a mock from there returns to the same setup
  await user.click(screen.getByRole('button', { name: 'AI Coach' }))
  expect(window.location.pathname).toBe('/coach')
  act(() => openMockSetup())
  expect(screen.getByRole('textbox', { name: 'Message the coordinator' })).toBe(draft)
  expect(draft).toHaveValue('Keep this while checking progress')
  expect(screen.getByRole('dialog', { name: 'How challenging should I make it?' })).toBeVisible()
})

test('back from setup opens Study with Mock picked; the old address lists all interviews', async () => {
  window.history.replaceState(null, '', '/mock-interviews/new')
  const user = userEvent.setup()
  render(<App />)
  const crumb = await screen.findByRole('navigation', { name: 'Breadcrumb' })
  expect(crumb).toHaveTextContent(/^AI Coach\/Study\/Setup/)
  await user.click(within(crumb).getByRole('button', { name: 'Back to Study' }))
  expect(window.location.pathname).toBe('/coach')
  expect(screen.getByRole('tab', { name: 'Study' })).toHaveAttribute('aria-selected', 'true')
  expect(screen.getByRole('button', { name: 'Session type: Mock interview' })).toBeInTheDocument()
  act(() => navigate('/mock-interviews'))
  expect(
    await screen.findByRole('heading', { level: 1, name: 'All interviews' }),
  ).toBeInTheDocument()
})

test('pending setup can resolve while Ask is open without starting an interview or stealing the route', async () => {
  let resolve!: (value: unknown) => void
  const fetch = vi.fn(
    () =>
      new Promise((done) => {
        resolve = done
      }),
  )
  vi.stubGlobal('fetch', fetch)
  window.history.replaceState(null, '', '/mock-interviews/new')
  const user = userEvent.setup()
  render(<App />)
  await user.type(
    await screen.findByRole('textbox', { name: 'Message the coordinator' }),
    'Start a technical interview{Enter}',
  )
  act(() => navigate('/ask'))
  // The request goes out only after the lazy question and learner imports
  await waitFor(() => expect(fetch).toHaveBeenCalled())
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
        all_of_list: false,
        start: true,
        reply: 'Ready.',
        note: '',
      }),
    }),
  )
  expect(window.location.pathname).toBe('/ask')
  act(() => openMockSetup())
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
  const props = { id: mock.id, onNew: () => {} }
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
  await waitFor(() => expect(fetch).toHaveBeenCalled())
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
