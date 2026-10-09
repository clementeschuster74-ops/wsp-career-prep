import { act, fireEvent, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { useState } from 'react'
import { AIComposer, useConversationVoice } from './AIComposer'

const { speech, voice, capability } = vi.hoisted(() => ({
  speech: {
    listening: false,
    transcript: '',
    error: null,
    start: vi.fn(),
    stop: vi.fn(),
    setTranscript: vi.fn(),
  },
  voice: { say: vi.fn(), hush: vi.fn() },
  capability: { speech: true, voice: true },
}))
vi.mock('@/lib/speech', () => ({
  get speechSupported() {
    return capability.speech
  },
  get voiceSupported() {
    return capability.voice
  },
  useSpeech: () => speech,
  useVoice: () => voice,
}))

beforeEach(() => {
  vi.clearAllMocks()
  speech.listening = false
  speech.transcript = ''
  capability.speech = capability.voice = true
})

test('composer keeps voice and send separate, supports actions, and does not send IME or Shift+Enter', async () => {
  const send = vi.fn(),
    action = vi.fn(),
    dictate = vi.fn(),
    talk = vi.fn()
  render(
    <AIComposer
      value="Keep my draft"
      onChange={() => {}}
      onSend={send}
      label="Message"
      onDictate={dictate}
      onVoice={talk}
      actions={[{ label: 'Choose lesson', onClick: action }]}
    />,
  )
  const user = userEvent.setup()
  const field = screen.getByRole('textbox')
  expect(field).toHaveAttribute('placeholder', 'Ask Coach')
  fireEvent.keyDown(field, { key: 'Enter', isComposing: true })
  fireEvent.keyDown(field, { key: 'Enter', shiftKey: true })
  expect(send).not.toHaveBeenCalled()
  fireEvent.keyDown(field, { key: 'Enter' })
  expect(send).toHaveBeenCalledTimes(1)
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  await user.click(screen.getByRole('button', { name: 'Start dictation' }))
  expect(talk).toHaveBeenCalledTimes(1)
  expect(dictate).toHaveBeenCalledTimes(1)
  await user.click(screen.getByLabelText('Coach actions'))
  await user.click(screen.getByRole('button', { name: 'Choose lesson' }))
  expect(action).toHaveBeenCalledTimes(1)
  expect(screen.getByLabelText('Coach actions')).toHaveFocus()
})

test('unsupported voice reports capability while preserving the text path', async () => {
  capability.speech = capability.voice = false
  const talk = vi.fn()
  render(
    <AIComposer
      value="Draft stays"
      onChange={() => {}}
      onSend={() => {}}
      label="Message"
      onDictate={talk}
      onVoice={talk}
      actions={[]}
    />,
  )
  await userEvent.setup().click(screen.getByRole('button', { name: 'Start voice conversation' }))
  expect(screen.getByRole('status')).toHaveTextContent('Voice is unavailable in this browser')
  expect(talk).not.toHaveBeenCalled()
  expect(screen.getByRole('textbox')).toHaveValue('Draft stays')
  expect(screen.getByRole('button', { name: 'Send' })).toBeEnabled()
})

function VoiceHarness({ active = true }: { active?: boolean }) {
  const [draft, setDraft] = useState('Typed draft')
  const audio = useConversationVoice(draft, setDraft, 'Coach reply', active)
  return (
    <AIComposer
      value={audio.speech.listening ? audio.speech.transcript : draft}
      onChange={setDraft}
      onSend={() => {}}
      label="Message"
      dictating={audio.speech.listening}
      actions={[]}
      {...audio}
    />
  )
}

test('voice is opt-in; mute, end and navigation block late playback from restarting recognition', async () => {
  const root = render(<VoiceHarness />)
  const user = userEvent.setup()
  expect(speech.start).not.toHaveBeenCalled()
  expect(voice.say).not.toHaveBeenCalled()
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  const afterPlayback = voice.say.mock.calls[0][1]
  await user.click(screen.getByRole('button', { name: 'Mute voice' }))
  act(afterPlayback)
  expect(speech.start).not.toHaveBeenCalled()
  await user.click(screen.getByRole('button', { name: 'Resume voice' }))
  expect(speech.start).toHaveBeenCalledWith('Typed draft')
  act(afterPlayback)
  expect(speech.start).toHaveBeenCalledTimes(1)
  speech.listening = true
  speech.transcript = 'Typed draft plus dictated words'
  root.rerender(<VoiceHarness />)
  await user.click(screen.getByRole('button', { name: 'End voice' }))
  const starts = speech.start.mock.calls.length
  act(afterPlayback)
  expect(speech.start).toHaveBeenCalledTimes(starts)
  speech.listening = false
  root.rerender(<VoiceHarness />)
  expect(screen.getByRole('textbox')).toHaveValue('Typed draft plus dictated words')
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  const afterRestart = voice.say.mock.calls.at(-1)![1]
  act(afterPlayback)
  expect(speech.start).toHaveBeenCalledTimes(starts)
  root.rerender(<VoiceHarness active={false} />)
  act(afterRestart)
  expect(speech.start).toHaveBeenCalledTimes(starts)
  expect(voice.hush).toHaveBeenCalled()
})

test('each mode can name what the composer is for', () => {
  render(
    <AIComposer
      value=""
      onChange={() => {}}
      onSend={() => {}}
      label="Your response"
      placeholder="Answer in your own words"
      onDictate={() => {}}
      onVoice={() => {}}
      actions={[]}
    />,
  )
  expect(screen.getByRole('textbox', { name: 'Your response' })).toHaveAttribute(
    'placeholder',
    'Answer in your own words',
  )
  expect(screen.getByRole('button', { name: 'Send' })).toBeDisabled()
})
