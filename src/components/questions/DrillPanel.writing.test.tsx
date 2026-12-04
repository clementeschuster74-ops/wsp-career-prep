import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { questionByNumber } from '@/data/questions'
import { DrillPanel } from './DrillPanel'

// Which drill turns ask for the reply as it is written (Accept: application/x-ndjson): only those
// whose reply is what the coach then says.
const asked: { kind: string; text?: string; streamed: boolean }[] = []
beforeEach(() => {
  asked.length = 0
  vi.stubGlobal(
    'fetch',
    async (_url: string, init: { body: string; headers: Record<string, string> }) => {
      const body = JSON.parse(init.body)
      asked.push({ kind: body.kind, text: body.text, streamed: 'Accept' in init.headers })
      return {
        ok: true,
        json: async () =>
          body.kind === 'attempt'
            ? {
                quality: 'strong',
                results: ['hit', 'hit', 'hit'],
                notes: ['Clear.', 'Clear.', 'Clear.'],
                fell_into_trap: false,
                takeaway: '',
                missed: [],
                delivery: 'pass',
                delivery_note: 'You led with the answer.',
                reply: 'Clean answer.',
              }
            : {
                reply: /shot/.test(body.text) ? 'Of course, go ahead.' : 'That is another topic.',
                off_topic: /bonus/.test(body.text),
                wants_retry: /again|shot/.test(body.text),
              },
      }
    },
  )
})
afterEach(() => vi.unstubAllGlobals())

test('a reply is written out only when it is what the coach will say', async () => {
  const user = userEvent.setup()
  render(<DrillPanel question={questionByNumber('ACC-5')!} startMode="chat" onClose={() => {}} />)
  const box = screen.getByRole('textbox', { name: 'Message' })
  await user.type(box, 'Non-cash, the cash went out as capex, and it saves taxes.{Enter}')
  await screen.findByRole('region', { name: 'Drill result' })
  // A question about the answer: written out. Off the question once: still the coach's own reply.
  await user.type(box, 'What is a typical bonus?{Enter}')
  await screen.findByText('That is another topic.')
  // Off the question a second time gets the app's handoff, so that reply is not written out first.
  await user.type(box, 'And the bonus in year two?{Enter}')
  await vi.waitFor(() => expect(asked).toHaveLength(3))
  // Asking to try again gets the app's own line.
  await user.type(box, 'Let me try again{Enter}')
  expect(await screen.findByText(/^Sure\. From the top:/)).toBeInTheDocument()
  expect(asked.map((turn) => [turn.kind, turn.streamed])).toEqual([
    ['attempt', true],
    ['chat', true],
    ['chat', false],
    ['chat', false],
  ])
})

test('a retry request only the AI recognises keeps the words it wrote, then asks the question', async () => {
  const x = questionByNumber('ACC-5')!
  const user = userEvent.setup()
  render(<DrillPanel question={x} startMode="chat" onClose={() => {}} />)
  const box = screen.getByRole('textbox', { name: 'Message' })
  await user.type(box, 'Non-cash, the cash went out as capex, and it saves taxes.{Enter}')
  await screen.findByRole('region', { name: 'Drill result' })
  // Not one of the app's own retry words, so the reply was asked for as it is written: what was
  // on screen is not swapped for another line.
  await user.type(box, 'Can I take another shot?{Enter}')
  // Followed by the question, in whichever of its wordings this drill asked.
  expect(await screen.findByText(/^Of course, go ahead\. \S/)).toBeInTheDocument()
  expect(screen.queryByText(/^Sure\. From the top:/)).not.toBeInTheDocument()
  expect(asked.at(-1)).toMatchObject({ kind: 'chat', streamed: true })
})
