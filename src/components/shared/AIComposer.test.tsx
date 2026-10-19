import { act, fireEvent, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { BookOpen, Square } from 'lucide-react'
import { useState } from 'react'
import { AIComposer, PAUSE_TO_SEND, useConversationVoice } from './AIComposer'

const { speech, voice, capability } = vi.hoisted(() => ({
  speech: {
    listening: false,
    transcribing: false,
    transcript: '',
    error: null,
    start: vi.fn(),
    stop: vi.fn(),
    abort: vi.fn(),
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
      actions={[
        { icon: BookOpen, label: 'Choose lesson', detail: 'From this topic', onClick: action },
        { icon: Square, label: 'End drill', onClick: () => {} },
      ]}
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
  // The + menu: rows named by their title and described by the line under it; arrows wrap, Escape
  // closes it back to +, and choosing a row closes it and runs the action
  const plus = screen.getByRole('button', { name: 'Coach actions' })
  await user.click(plus)
  expect(plus).toHaveAttribute('aria-expanded', 'true')
  const row = screen.getByRole('menuitem', { name: 'Choose lesson' })
  expect(row).toHaveFocus()
  expect(row).toHaveAccessibleDescription('From this topic')
  await user.keyboard('{ArrowUp}')
  expect(screen.getByRole('menuitem', { name: 'End drill' })).toHaveFocus()
  await user.keyboard('{Escape}')
  expect(screen.queryByRole('menu')).not.toBeInTheDocument()
  expect(plus).toHaveFocus()
  await user.keyboard('{ArrowDown}')
  await user.keyboard('{Enter}')
  expect(action).toHaveBeenCalledTimes(1)
  expect(screen.queryByRole('menu')).not.toBeInTheDocument()
  expect(plus).toHaveFocus()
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
  const voice = screen.getByRole('button', { name: 'Start voice conversation' })
  // Kept in place, dimmed, with the reason as its description
  expect(voice).toHaveAttribute('aria-disabled', 'true')
  expect(voice).toHaveAccessibleDescription("Voice isn't available right now. You can keep typing.")
  await userEvent.setup().click(voice)
  expect(screen.getByRole('status')).toHaveTextContent("Voice isn't available right now")
  expect(talk).not.toHaveBeenCalled()
  expect(screen.getByRole('textbox')).toHaveValue('Draft stays')
  expect(screen.getByRole('button', { name: 'Send' })).toBeEnabled()
})

test('voice on keeps the pill: mute and end replace dictate, voice and send, and typing still sends', async () => {
  const send = vi.fn(),
    mute = vi.fn(),
    end = vi.fn()
  const props = {
    value: 'Typed while talking',
    onChange: () => {},
    onSend: send,
    label: 'Message',
    onDictate: () => {},
    onVoice: () => {},
    actions: [{ icon: BookOpen, label: 'Choose lesson', onClick: () => {} }],
    voiceActive: true,
    onMuteVoice: mute,
    onEndVoice: end,
  }
  const root = render(<AIComposer {...props} />)
  for (const name of ['Send', 'Start dictation', 'Start voice conversation'])
    expect(screen.queryByRole('button', { name })).not.toBeInTheDocument()
  expect(screen.queryByRole('status')).not.toBeInTheDocument()
  expect(screen.getByLabelText('Coach actions')).toBeInTheDocument()
  const toggle = screen.getByRole('button', { name: 'Mute microphone' })
  expect(toggle).toHaveAttribute('aria-pressed', 'false')
  expect(toggle).toHaveAttribute('title', 'Mute microphone')
  const user = userEvent.setup()
  toggle.focus()
  await user.keyboard('{Enter}')
  expect(mute).toHaveBeenCalledTimes(1)
  root.rerender(<AIComposer {...props} voiceMicOff />)
  expect(toggle).toHaveAttribute('aria-pressed', 'true')
  // The name and tooltip stay put; only the pressed state changes
  expect(toggle).toHaveAccessibleName('Mute microphone')
  expect(toggle).toHaveAttribute('title', 'Mute microphone')
  fireEvent.keyDown(screen.getByRole('textbox'), { key: 'Enter' })
  expect(send).toHaveBeenCalledTimes(1)
  await user.click(screen.getByRole('button', { name: 'End voice' }))
  expect(end).toHaveBeenCalledTimes(1)
})

function VoiceHarness({
  active = true,
  onSend = () => {},
}: {
  active?: boolean
  onSend?: () => void
}) {
  const [draft, setDraft] = useState('Typed draft')
  const audio = useConversationVoice(draft, setDraft, 'Coach reply', active)
  return (
    <AIComposer
      value={audio.speech.listening ? audio.speech.transcript : draft}
      onSend={onSend}
      label="Message"
      dictating={audio.speech.listening}
      actions={[]}
      {...audio}
    />
  )
}

test('voice is opt-in; mute turns off only the mic; end and navigation block late playback', async () => {
  const root = render(<VoiceHarness />)
  const user = userEvent.setup()
  expect(speech.start).not.toHaveBeenCalled()
  expect(voice.say).not.toHaveBeenCalled()
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  // The button stays in its slot as End voice, so keyboard focus isn't lost.
  expect(screen.getByRole('button', { name: 'End voice' })).toHaveFocus()
  const afterPlayback = voice.say.mock.calls[0][1]
  const mute = screen.getByRole('button', { name: 'Mute microphone' })
  await user.click(mute)
  expect(mute).toHaveAttribute('aria-pressed', 'true')
  expect(voice.hush).not.toHaveBeenCalled()
  act(afterPlayback)
  expect(speech.start).not.toHaveBeenCalled()
  await user.click(mute)
  expect(speech.start).toHaveBeenCalledWith('Typed draft')
  speech.listening = true
  speech.transcript = 'Typed draft plus dictated words'
  root.rerender(<VoiceHarness />)
  // As the real recognizer does, stopping closes the mic in the same render.
  speech.stop.mockImplementationOnce(() => {
    speech.listening = false
  })
  await user.click(screen.getByRole('button', { name: 'End voice' }))
  const starts = speech.start.mock.calls.length
  act(afterPlayback)
  expect(speech.start).toHaveBeenCalledTimes(starts)
  speech.listening = false
  root.rerender(<VoiceHarness />)
  expect(screen.getByRole('textbox')).toHaveValue('Typed draft plus dictated words')
  expect(screen.getByRole('button', { name: 'Start voice conversation' })).toHaveFocus()
  await user.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  const afterRestart = voice.say.mock.calls.at(-1)![1]
  act(afterPlayback)
  expect(speech.start).toHaveBeenCalledTimes(starts)
  root.rerender(<VoiceHarness active={false} />)
  act(afterRestart)
  expect(speech.start).toHaveBeenCalledTimes(starts)
  expect(voice.hush).toHaveBeenCalled()
})

test('with voice on, a pause sends the spoken words, and typing takes over from the mic', () => {
  vi.useFakeTimers()
  const send = vi.fn()
  const root = render(<VoiceHarness onSend={send} />)
  fireEvent.click(screen.getByRole('button', { name: 'Start voice conversation' }))
  act(voice.say.mock.calls[0][1])
  speech.listening = true
  speech.transcript = 'Spoken answer'
  root.rerender(<VoiceHarness onSend={send} />)
  const field = screen.getByRole('textbox')
  expect(field).toHaveValue('Spoken answer')
  expect(field).toHaveAttribute('placeholder', 'Listening… pause to send')
  expect(field).not.toHaveAttribute('readonly')
  // A thinking pause shorter than PAUSE_TO_SEND doesn't cut the answer off
  act(() => vi.advanceTimersByTime(PAUSE_TO_SEND - 1))
  expect(send).not.toHaveBeenCalled()
  act(() => vi.advanceTimersByTime(1))
  expect(send).toHaveBeenCalledTimes(1)
  fireEvent.change(field, { target: { value: 'Spoken answer, typed' } })
  // Typing takes over: words still being transcribed are dropped, not added after it
  expect(speech.abort).toHaveBeenCalled()
  speech.listening = false
  root.rerender(<VoiceHarness onSend={send} />)
  expect(field).toHaveValue('Spoken answer, typed')
  // Typing closed the mic: the toggle says so, and pressing it opens the mic again
  const toggle = screen.getByRole('button', { name: 'Mute microphone' })
  expect(toggle).toHaveAttribute('aria-pressed', 'true')
  expect(field).toHaveAttribute('placeholder', 'Ask Coach')
  speech.start.mockClear()
  fireEvent.click(toggle)
  expect(speech.start).toHaveBeenCalledWith('Spoken answer, typed')
  fireEvent.keyDown(field, { key: 'Enter' })
  expect(send).toHaveBeenCalledTimes(2)
  vi.useRealTimers()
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
  // No actions, no + menu
  expect(screen.getByLabelText('Coach actions').closest('.wsp-composer-more')).toHaveAttribute(
    'hidden',
  )
})

test('an attachment sits inside the composer', () => {
  render(
    <AIComposer
      value=""
      onChange={() => {}}
      onSend={() => {}}
      label="Your response"
      onDictate={() => {}}
      actions={[{ icon: BookOpen, label: 'Attach', onClick: () => {} }]}
      attachment={<span>ACC-1 attached</span>}
    />,
  )
  expect(screen.getByText('ACC-1 attached').closest('form')).toHaveClass('wsp-ai-composer')
  expect(screen.getByLabelText('Coach actions').closest('.wsp-composer-more')).not.toHaveAttribute(
    'hidden',
  )
})

test('dictating, it is a recorder as in ChatGPT: the words hidden till Stop puts them in the field, Cancel brings the draft back', async () => {
  const user = userEvent.setup()
  const onChange = vi.fn()
  const onDictate = vi.fn()
  const onSend = vi.fn()
  const props = { onChange, onDictate, onSend, label: 'Message', actions: [] }
  const { rerender } = render(<AIComposer {...props} value="Draft" />)
  await user.click(screen.getByRole('button', { name: 'Start dictation' }))
  rerender(<AIComposer {...props} value="Draft and more" dictating />)
  expect(screen.getByRole('status')).toHaveTextContent('Listening')
  expect(screen.getByText(/Draft and more/)).not.toBeVisible()
  expect(screen.queryByRole('textbox')).toBeNull()
  expect(screen.getByRole('button', { name: 'Stop dictation' })).toHaveFocus()
  await user.click(screen.getByRole('button', { name: 'Cancel dictation' }))
  expect(onDictate).toHaveBeenCalledTimes(2)
  expect(onChange).toHaveBeenLastCalledWith('Draft')
  await user.click(screen.getByRole('button', { name: 'Stop dictation' }))
  expect(onDictate).toHaveBeenCalledTimes(3)
  // Send stops, and sends once the last words are transcribed into the field
  await user.click(screen.getByRole('button', { name: 'Send' }))
  expect(onDictate).toHaveBeenCalledTimes(4)
  rerender(<AIComposer {...props} value="Draft and more" dictating transcribing />)
  expect(screen.getByRole('status')).toHaveTextContent('Transcribing…')
  expect(onSend).not.toHaveBeenCalled()
  rerender(<AIComposer {...props} value="Draft and more, finished" />)
  expect(onSend).toHaveBeenCalledTimes(1)
  // Nothing heard, Send just stops
  rerender(<AIComposer {...props} value="" dictating />)
  await user.click(screen.getByRole('button', { name: 'Send' }))
  expect(onDictate).toHaveBeenCalledTimes(5)
  rerender(<AIComposer {...props} value="" />)
  expect(onSend).toHaveBeenCalledTimes(1)
})

test('a mic error goes once the student types instead, and comes back if it happens again', async () => {
  function Host({ error }: { error: string | null }) {
    const [value, setValue] = useState('')
    return (
      <AIComposer
        value={value}
        onChange={setValue}
        onSend={() => {}}
        label="Your answer"
        onDictate={() => {}}
        actions={[]}
        error={error}
      />
    )
  }
  const blocked = 'Microphone access is needed for voice.'
  const view = render(<Host error={blocked} />)
  expect(screen.getByRole('status')).toHaveTextContent(blocked)
  await userEvent.setup().type(screen.getByRole('textbox'), 'Net income')
  expect(screen.queryByRole('status')).toBeNull()
  view.rerender(<Host error={null} />)
  view.rerender(<Host error={blocked} />)
  expect(screen.getByRole('status')).toHaveTextContent(blocked)
})
