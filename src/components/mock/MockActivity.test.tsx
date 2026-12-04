import { act, render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { DEFAULT_SETUP } from '@/data/mock'
import { startMock } from '@/data/mockRun'
import { mockById, saveMock } from '@/data/progress'
import { LiveVoice } from '@/lib/liveVoice'
import { InterviewRunner } from './InterviewRunner'
import { MockCoordinator } from './MockCoordinator'

const { speech, voice, spoken } = vi.hoisted(() => ({
  speech: {
    listening: false,
    transcribing: false,
    transcript: '',
    error: null,
    start: vi.fn(),
    stop: vi.fn(async () => ''),
    abort: vi.fn(),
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

afterEach(() => {
  vi.useRealTimers()
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
})

// GPT-Live is faked at the engine's edges: start() opens the session at once and send() records the
// events it would put on the data channel. Everything between (delegation, the turn, saving) is real.
const live = vi.hoisted(() => ({
  voice: null as unknown as LiveVoice,
  sent: [] as Record<string, unknown>[],
}))
const event = (e: Record<string, unknown>) => act(() => live.voice['onEvent'](e))
const commentary = () => live.sent.filter((e) => e.type === 'session.commentary.append')
const firstQuestion = (id: string) => mockById(id)!.rounds[0].turns[0].text

function fakeLiveVoice() {
  live.sent = []
  vi.stubGlobal('RTCPeerConnection', class {})
  vi.spyOn(LiveVoice.prototype, 'start').mockImplementation(async function (
    this: LiveVoice,
    opening = '',
  ) {
    live.voice = this
    this['send'] = (type: string, fields: Record<string, unknown> = {}) =>
      void live.sent.push({ type, ...fields })
    this['opening'] = opening
    this['onEvent']({ type: 'session.started' })
  })
}

test('a spoken answer goes through the typed turn: saved and scored, and the next question is spoken', async () => {
  fakeLiveVoice()
  const mock = startMock(DEFAULT_SETUP, 'Investment Banking', { drills: {}, starred: {} })
  saveMock(mock)
  render(<InterviewRunner id={mock.id} onNew={() => {}} />)
  await userEvent.setup().click(screen.getByRole('button', { name: 'Start voice conversation' }))
  // The question on the table is said first
  expect(commentary()[0]).toMatchObject({ delegation_id: null, content: firstQuestion(mock.id) })
  event({ type: 'session.input_transcript.delta', delta: 'Revenue goes up, cash goes down.' })
  event({ type: 'session.delegation.created', delegation: { id: 'del_1' } })
  await waitFor(() => expect(commentary()).toHaveLength(2))
  const saved = mockById(mock.id)!.rounds[0]
  expect(saved.turns[1]).toEqual({ from: 'student', text: 'Revenue goes up, cash goes down.' })
  expect(saved.answers).toHaveLength(1)
  expect(commentary()[1]).toEqual(
    expect.objectContaining({
      delegation_id: 'del_1',
      content: saved.turns
        .slice(2)
        .map((t) => t.text)
        .join(' '),
    }),
  )
  expect(commentary()[1].content).toBeTruthy()
})

test('in voice, typing goes through sendText; mute is mic-only; the notice shows in the status line', async () => {
  fakeLiveVoice()
  const mock = startMock(DEFAULT_SETUP, 'Investment Banking', { drills: {}, starred: {} })
  saveMock(mock)
  render(<InterviewRunner id={mock.id} onNew={() => {}} />)
  const user = userEvent.setup()
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  expect(screen.getByRole('button', { name: 'End voice' })).toHaveFocus()
  expect(screen.queryByRole('button', { name: 'Send' })).not.toBeInTheDocument()
  await user.type(screen.getByRole('textbox', { name: 'Your answer' }), 'Typed in voice{Enter}')
  await waitFor(() =>
    expect(mockById(mock.id)!.rounds[0].turns).toContainEqual({
      from: 'student',
      text: 'Typed in voice',
    }),
  )
  await waitFor(() => expect(commentary()).toHaveLength(2))
  expect(commentary()[1].delegation_id).toBeNull()
  const mute = screen.getByRole('button', { name: 'Mute microphone' })
  await user.click(mute)
  expect(mute).toHaveAttribute('aria-pressed', 'true')
  // The session stays on; only the mic is off
  expect(live.voice.getSnapshot()).toMatchObject({ muted: true, endReason: null })
  expect(screen.getByRole('button', { name: 'End voice' })).toBeInTheDocument()
  act(() => live.voice['set']({ notice: 'About 2 minutes left in this voice session' }))
  // In the composer's status line, above the field
  expect(
    screen.getByText('About 2 minutes left in this voice session').closest('[role=status]'),
  ).toHaveClass('wsp-composer-status')
})

test('text typed while voice is connecting stays in the field and is sent once voice is live', async () => {
  fakeLiveVoice()
  vi.spyOn(LiveVoice.prototype, 'start').mockImplementation(async function (this: LiveVoice) {
    live.voice = this
    this['send'] = (type: string, fields: Record<string, unknown> = {}) =>
      void live.sent.push({ type, ...fields })
    this['set']({ status: 'connecting' })
  })
  const mock = startMock(DEFAULT_SETUP, 'Investment Banking', { drills: {}, starred: {} })
  saveMock(mock)
  render(<InterviewRunner id={mock.id} onNew={() => {}} />)
  const user = userEvent.setup()
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  expect(screen.getByText('Connecting voice…')).toBeInTheDocument()
  const box = screen.getByRole('textbox', { name: 'Your answer' })
  await user.type(box, 'Typed while connecting{Enter}')
  expect(box).toHaveValue('Typed while connecting')
  expect(mockById(mock.id)!.rounds[0].turns).toHaveLength(1)
  event({ type: 'session.started' })
  await user.type(box, '{Enter}')
  expect(box).toHaveValue('')
  await waitFor(() =>
    expect(mockById(mock.id)!.rounds[0].turns).toContainEqual({
      from: 'student',
      text: 'Typed while connecting',
    }),
  )
})

test('voice that is not set up says so, and typing still works', async () => {
  fakeLiveVoice()
  vi.spyOn(LiveVoice.prototype, 'start').mockImplementation(async function (this: LiveVoice) {
    this['set']({
      status: 'error',
      error: { code: 'not-configured', message: 'Voice isn’t set up on this server.' },
    })
  })
  const mock = startMock(DEFAULT_SETUP, 'Investment Banking', { drills: {}, starred: {} })
  saveMock(mock)
  render(<InterviewRunner id={mock.id} onNew={() => {}} />)
  const user = userEvent.setup()
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  expect(screen.getByRole('status')).toHaveTextContent('Voice isn’t set up on this server.')
  await user.type(screen.getByRole('textbox', { name: 'Your answer' }), 'A typed answer{Enter}')
  await waitFor(() =>
    expect(mockById(mock.id)!.rounds[0].turns).toContainEqual({
      from: 'student',
      text: 'A typed answer',
    }),
  )
})

test('pausing the retained interviewer ends voice and keeps the dictated draft', async () => {
  fakeLiveVoice()
  const mock = startMock(DEFAULT_SETUP, 'Investment Banking', { drills: {}, starred: {} })
  saveMock(mock)
  const props = { id: mock.id, onNew: () => {} }
  const root = render(<InterviewRunner {...props} />)
  await userEvent.setup().click(screen.getByRole('button', { name: 'Start voice conversation' }))
  root.rerender(<InterviewRunner {...props} active={false} />)
  expect(live.sent.map((e) => e.type)).toContain('session.close')
  event({ type: 'session.closed', usage: { seconds: 12 } })
  expect(screen.getByRole('button', { name: 'Start voice conversation' })).toBeInTheDocument()
  // Plain dictation (voice off) is kept as a draft when the interviewer is paused
  root.rerender(<InterviewRunner {...props} />)
  speech.listening = true
  speech.transcript = 'Dictated answer in progress'
  root.rerender(<InterviewRunner {...props} />)
  root.rerender(<InterviewRunner {...props} active={false} />)
  expect(speech.stop).toHaveBeenCalled()
  speech.listening = false
  root.rerender(<InterviewRunner {...props} active={false} />)
  expect(screen.getByRole('textbox', { name: 'Your answer' })).toHaveValue(
    'Dictated answer in progress',
  )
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
