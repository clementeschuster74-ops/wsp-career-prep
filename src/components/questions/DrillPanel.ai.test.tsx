import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { questionByNumber } from '@/data/questions'
import { DrillPanel } from './DrillPanel'

// A fake drill server standing in for server/drill.ts calling Claude: the first attempt is partial
// and gets coaching; the retry is strong and gets the debrief.
const calls: { kind: string; attempt?: number; final?: boolean; history?: unknown[] }[] = []
function fakeServer(body: (typeof calls)[number]) {
  calls.push(body)
  if (body.kind === 'attempt' && body.attempt === 1)
    return {
      quality: 'partial',
      results: ['hit', 'missed', 'partial'],
      notes: ['You nailed the non-cash point.', 'No mention of capex.', 'Tax shield only hinted.'],
      fell_into_trap: true,
      takeaway: '',
      missed: [],
      reply:
        'Right, it cuts net income without cash leaving. Think about when the cash left. Try it once more.',
    }
  if (body.kind === 'attempt')
    return {
      quality: 'strong',
      results: ['hit', 'hit', 'hit'],
      notes: ['Clear.', 'Now you placed it in investing.', 'Tax shield covered.'],
      fell_into_trap: false,
      takeaway: '',
      missed: [],
      reply: 'Much better. You added where the cash went. Keep the tax shield line crisp.',
    }
  return { reply: 'Right.', off_topic: false, wants_retry: false }
}

beforeEach(() => {
  calls.length = 0
  vi.stubGlobal('fetch', async (_url: string, init: { body: string }) => ({
    ok: true,
    json: async () => fakeServer(JSON.parse(init.body)),
  }))
})
afterEach(() => vi.unstubAllGlobals())

test('with AI set up, the drill coaches one retry in its own words, then scores and debriefs', async () => {
  const user = userEvent.setup()
  render(<DrillPanel question={questionByNumber('ACC-5')!} startMode="chat" onClose={() => {}} />)
  const box = screen.getByRole('textbox', { name: 'Message' })
  await user.type(box, 'It is non-cash, so you add it back.{Enter}')
  // The AI's coaching, not the stock line
  expect(
    await screen.findByText(/Think about when the cash left\. Try it once more\./),
  ).toBeInTheDocument()

  await user.type(box, 'Non-cash, the cash went out as capex, and it saves taxes.{Enter}')
  expect(
    await screen.findByText(
      'Much better. You added where the cash went. Keep the tax shield line crisp.',
    ),
  ).toBeInTheDocument()
  const result = within(await screen.findByRole('region', { name: 'Drill result' }))
  expect(result.getByText(/Score: 10\/10/)).toBeInTheDocument()
  expect(result.getByText('First try: 5/10')).toBeInTheDocument()
  // The debrief is part of the result, and a full score needs no stronger version
  expect(result.getByText(/Much better\. You added where the cash went/)).toBeInTheDocument()
  expect(result.queryByText('A stronger version would sound like:')).not.toBeInTheDocument()
  expect(result.queryByText(/Scored without AI/)).not.toBeInTheDocument()

  // One interviewer across the drill: each call sees the conversation so far, and the retry is final
  expect(calls.map((c) => [c.kind, c.attempt, c.final])).toEqual([
    ['attempt', 1, false],
    ['attempt', 2, true],
  ])
  expect(calls[1].history!.length).toBeGreaterThan(2)
})

test('a retry that only gives a piece is asked once more for the whole answer, which is what gets scored', async () => {
  const seen: { attempt?: number; nudged?: boolean }[] = []
  vi.stubGlobal('fetch', async (_url: string, init: { body: string }) => {
    const body = JSON.parse(init.body)
    seen.push(body)
    const reply =
      body.attempt === 1
        ? {
            quality: 'partial',
            results: ['hit', 'missed', 'missed'],
            notes: ['Right.', 'No capex.', 'No tax shield.'],
            fell_into_trap: false,
            takeaway: '',
            missed: [],
            reply: 'Good start. Think about when the cash left. Give me the whole answer again.',
          }
        : !body.nudged
          ? {
              quality: 'fragment',
              results: ['missed', 'hit', 'missed'],
              notes: ['', '', ''],
              fell_into_trap: false,
              takeaway: '',
              missed: [],
              reply: 'That’s one piece. Give me the full answer from the top.',
            }
          : {
              quality: 'strong',
              results: ['hit', 'hit', 'hit'],
              notes: ['Clear.', 'Capex placed.', 'Tax shield covered.'],
              fell_into_trap: false,
              takeaway: '',
              missed: [],
              reply: 'That’s the whole answer, nicely put together.',
            }
    return { ok: true, json: async () => reply }
  })
  const user = userEvent.setup()
  render(<DrillPanel question={questionByNumber('ACC-5')!} startMode="chat" onClose={() => {}} />)
  const box = screen.getByRole('textbox', { name: 'Message' })
  await user.type(box, 'It is non-cash, so you add it back.{Enter}')
  await screen.findByText(/Give me the whole answer again\./)
  await user.type(box, 'The cash went out as capex.{Enter}')
  expect(await screen.findByText(/Give me the full answer from the top\./)).toBeInTheDocument()
  expect(screen.queryByRole('region', { name: 'Drill result' })).not.toBeInTheDocument()

  await user.type(box, 'Non-cash, the cash went out as capex, and it saves taxes.{Enter}')
  const result = within(await screen.findByRole('region', { name: 'Drill result' }))
  expect(result.getByText(/Score: 10\/10/)).toBeInTheDocument()
  expect(seen.map((b) => [b.attempt, !!b.nudged])).toEqual([
    [1, false],
    [2, false],
    [2, true],
  ])
})
