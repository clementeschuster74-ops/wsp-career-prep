import { act, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'

// A fake browser mic and voice. They have to exist before the drill's modules load, since those
// check for speech support once.
const recognizers: Recognizer[] = []
const spoken: string[] = []

class Recognizer {
  onresult: ((e: unknown) => void) | null = null
  onerror = null
  onend: (() => void) | null = null
  start() {
    recognizers.push(this)
  }
  stop() {
    this.onend?.()
  }
  abort() {}
  say(text: string) {
    this.onresult?.({
      resultIndex: 0,
      results: [Object.assign([{ transcript: text }], { isFinal: true })],
    })
  }
}
Object.assign(
  window,
  {
    webkitSpeechRecognition: Recognizer,
    speechSynthesis: {
      speak: (u: { text: string; onend?: () => void }) => {
        spoken.push(u.text)
        setTimeout(() => u.onend?.(), 0)
      },
      cancel: () => {},
    },
    SpeechSynthesisUtterance: class {
      text: string
      constructor(text: string) {
        this.text = text
      }
    },
  },
  15_000,
)

test('voice mode: asked aloud, words hidden while talking, a natural back-and-forth, then the transcript in chat', async () => {
  const { DrillPanel } = await import('./DrillPanel')
  const { questionByNumber } = await import('@/data/questions')
  const question = questionByNumber('ACC-5')!
  const user = userEvent.setup()
  render(<DrillPanel question={question} startMode="voice" onClose={() => {}} />)

  // The interviewer asks, then listens; the student's words don't show while they talk
  // It opens with one of the question's wordings, picked at random
  const wordings = [question.q, ...(question.variants ?? [])]
  await waitFor(() => expect(spoken).toHaveLength(1))
  expect(wordings).toContain(spoken[0])
  await waitFor(() => expect(screen.getByRole('img', { name: 'Listening' })).toBeInTheDocument())
  act(() => recognizers[0].say('Depreciation lowers net income but is not a cash outflow'))
  expect(screen.queryByText(/is not a cash outflow/)).not.toBeInTheDocument()

  // Tapping the orb (or pausing) ends the turn; it goes straight to the interviewer
  await user.click(screen.getByRole('button', { name: 'I’m done answering' }))

  // Short of strong: coaching is spoken, then the mic opens for one more full attempt
  await waitFor(() => expect(spoken).toHaveLength(2))
  await waitFor(() => expect(recognizers).toHaveLength(2))
  act(() =>
    recognizers[1].say(
      'Depreciation lowers net income but is not a cash outflow, and the cash went out earlier as capex in investing',
    ),
  )
  await user.click(screen.getByRole('button', { name: 'I’m done answering' }))

  // Results are for reading: back in the chat, with the whole exchange transcribed
  const drill = within(screen.getByRole('region', { name: 'Drill' }))
  expect(await drill.findByRole('region', { name: 'Drill result' })).toHaveTextContent(
    /^(Shaky|Almost There|Nailed It)/,
  )
  expect(
    drill.getByText('Depreciation lowers net income but is not a cash outflow'),
  ).toBeInTheDocument()
  expect(spoken.at(-1)).toBe('Here’s how you did.')

  // Try again goes back to voice mode and asks out loud, since they'd been talking
  await user.click(drill.getByRole('button', { name: /^Try again/ }))
  await waitFor(() => expect(spoken.at(-1)).toMatch(/^Sure\. From the top:/))
  expect(screen.getByRole('img', { name: /Interviewer speaking|Listening/ })).toBeInTheDocument()
}, 15_000)

test('the mic keeps listening through a browser auto-stop, and ignores late results from an old session', async () => {
  recognizers.length = 0
  spoken.length = 0
  const { DrillPanel } = await import('./DrillPanel')
  const { questionByNumber } = await import('@/data/questions')
  const question = questionByNumber('ACC-5')!
  const user = userEvent.setup()
  render(<DrillPanel question={question} startMode="voice" onClose={() => {}} />)
  await waitFor(() => expect(recognizers).toHaveLength(1))

  // Chrome ends the session on its own after a pause; a new one picks up the answer so far
  act(() => recognizers[0].say('Depreciation lowers net income'))
  act(() => recognizers[0].onend?.())
  expect(recognizers).toHaveLength(2)
  act(() => recognizers[1].say('but is not a cash outflow'))
  await user.click(screen.getByRole('button', { name: 'I’m done answering' }))

  // The follow-up turn: a late result from the first answer's session must not replace it
  await waitFor(() => expect(recognizers).toHaveLength(3))
  act(() => recognizers[1].say('but is not a cash outflow (late)'))
  act(() => recognizers[2].say('The cash went out earlier as capex in investing'))
  await user.click(screen.getByRole('button', { name: 'I’m done answering' }))

  const drill = within(screen.getByRole('region', { name: 'Drill' }))
  await drill.findByRole('region', { name: 'Drill result' })
  expect(
    drill.getByText('Depreciation lowers net income but is not a cash outflow'),
  ).toBeInTheDocument()
  expect(drill.getByText('The cash went out earlier as capex in investing')).toBeInTheDocument()
  expect(drill.queryByText(/\(late\)/)).not.toBeInTheDocument()
}, 15_000)

test('an answer typed while the interviewer is speaking stops that line from opening the mic', async () => {
  recognizers.length = 0
  spoken.length = 0
  const held: { onend?: () => void }[] = []
  const synth = window.speechSynthesis as unknown as { speak: (u: unknown) => void }
  const speak = synth.speak
  synth.speak = (u) => {
    const line = u as { text: string; onend?: () => void }
    spoken.push(line.text)
    held.push(line)
  }
  // The interviewer's reply waits until the test lets it through
  let reply = () => {}
  const fetch = vi
    .spyOn(globalThis, 'fetch')
    .mockImplementation((url) =>
      String(url) === '/api/drill'
        ? new Promise((_, fail) => (reply = () => fail(new Error('offline'))))
        : Promise.reject(new Error('offline')),
    )
  try {
    const { DrillPanel } = await import('./DrillPanel')
    const { questionByNumber } = await import('@/data/questions')
    const user = userEvent.setup()
    render(
      <DrillPanel question={questionByNumber('ACC-5')!} startMode="voice" onClose={() => {}} />,
    )
    await waitFor(() => expect(spoken).toHaveLength(1))
    // The question shows as a caption under the orb
    expect(screen.getByText(spoken[0])).toBeInTheDocument()
    await user.type(
      screen.getByRole('textbox', { name: 'Message' }),
      'Depreciation lowers net income but is not a cash outflow{Enter}',
    )
    // The first line ends late, while the interviewer is still thinking: the mic stays closed
    act(() => held[0].onend?.())
    expect(recognizers).toHaveLength(0)
    expect(screen.queryByRole('img', { name: 'Listening' })).not.toBeInTheDocument()
    // It opens after the interviewer's reply instead
    act(reply)
    await waitFor(() => expect(spoken).toHaveLength(2))
    act(() => held[1].onend?.())
    expect(recognizers).toHaveLength(1)
  } finally {
    synth.speak = speak
    fetch.mockRestore()
  }
}, 15_000)

test('Cancel dictation brings back the typed draft, not the words that were still arriving', async () => {
  recognizers.length = 0
  const { DrillPanel } = await import('./DrillPanel')
  const { questionByNumber } = await import('@/data/questions')
  const user = userEvent.setup()
  render(<DrillPanel question={questionByNumber('ACC-5')!} startMode="chat" onClose={() => {}} />)
  const field = await screen.findByRole('textbox', { name: 'Message' })
  await user.type(field, 'My own start')
  await user.click(screen.getByRole('button', { name: 'Start dictation' }))
  await waitFor(() => expect(recognizers).toHaveLength(1))
  const r = recognizers[0]
  act(() => r.say('words to throw away'))
  // A real recognizer's last words come a moment after stop.
  r.stop = () => void setTimeout(() => r.onend?.(), 20)
  await user.click(screen.getByRole('button', { name: 'Cancel dictation' }))
  await act(() => new Promise((done) => setTimeout(done, 60)))
  expect(screen.getByRole('textbox', { name: 'Message' })).toHaveValue('My own start')
})
