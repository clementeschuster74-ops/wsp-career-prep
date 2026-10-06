import { act, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { DEFAULT_SETUP, startMock } from '@/data/mock'
import { saveMock } from '@/data/progress'
import { InterviewRunner } from './InterviewRunner'
import { MockCoordinator } from './MockCoordinator'

const { speech, voice, spoken } = vi.hoisted(() => ({
  speech: {
    listening: false,
    transcript: '',
    error: null,
    start: vi.fn(),
    stop: vi.fn(),
    setTranscript: vi.fn(),
  },
  voice: { say: vi.fn(), hush: vi.fn() },
  spoken: { callback: undefined as (() => void) | undefined },
}))
vi.mock('@/lib/speech', () => ({
  speechSupported: true,
  voiceSupported: true,
  useSpeech: () => speech,
  useVoice: () => voice,
}))
beforeEach(() => {
  speech.listening = false
  speech.transcript = ''
  spoken.callback = undefined
  vi.clearAllMocks()
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({ ok: false })),
  )
  voice.say.mockImplementation((_text, done) => {
    spoken.callback = done
  })
})

afterEach(() => vi.useRealTimers())

test('pausing the retained interviewer saves dictation and blocks late voice/autosubmit callbacks', async () => {
  const mock = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
    'Investment Banking',
    { drills: {}, starred: {} },
  )
  saveMock(mock)
  const props = { id: mock.id, onExit: () => {}, onNew: () => {} }
  const root = render(<InterviewRunner {...props} />)
  await userEvent.setup().click(screen.getByRole('button', { name: 'Talk it through' }))
  expect(voice.say).toHaveBeenCalledTimes(1)
  const lateCallback = spoken.callback!
  act(() => lateCallback())
  vi.useFakeTimers()
  speech.listening = true
  speech.transcript = 'Dictated answer in progress'
  root.rerender(<InterviewRunner {...props} />)
  root.rerender(<InterviewRunner {...props} active={false} />)
  expect(speech.stop).toHaveBeenCalled()
  expect(voice.hush).toHaveBeenCalled()
  speech.listening = false
  root.rerender(<InterviewRunner {...props} active={false} />)
  expect(screen.getByRole('textbox', { name: 'Your answer' })).toHaveValue(
    'Dictated answer in progress',
  )
  const starts = speech.start.mock.calls.length
  act(() => lateCallback())
  expect(speech.start).toHaveBeenCalledTimes(starts)
  act(() => vi.advanceTimersByTime(3000))
  expect(fetch).not.toHaveBeenCalled()
})

test('pausing setup saves current dictation without sending or selecting a hidden option', async () => {
  const root = render(<MockCoordinator start={null} />)
  speech.listening = true
  speech.transcript = 'My unfinished setup instruction'
  root.rerender(<MockCoordinator start={null} />)
  root.rerender(<MockCoordinator start={null} active={false} />)
  expect(speech.stop).toHaveBeenCalled()
  speech.listening = false
  root.rerender(<MockCoordinator start={null} active={false} />)
  expect(screen.getByRole('textbox', { name: 'Message the coordinator' })).toHaveValue(
    'My unfinished setup instruction',
  )
  await userEvent.setup().keyboard('2')
  expect(
    screen.getByRole('dialog', { name: 'What kind of interview would you like to run?' }),
  ).toBeInTheDocument()
  expect(fetch).not.toHaveBeenCalled()
})
