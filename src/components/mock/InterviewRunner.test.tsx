import { act, cleanup, render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { DEFAULT_SETUP } from '@/data/mock'
import { startMock } from '@/data/mockRun'
import { mockById, resetProgress, saveMock } from '@/data/progress'
import { InterviewRunner } from './InterviewRunner'

// Voice, when a test sets `fakeVoice.status`: the real composer hook with the call in that state,
// and what the student typed collected in `sent`.
const fakeVoice = vi.hoisted(() => ({ status: null as string | null, sent: [] as string[] }))
vi.mock('@/lib/liveVoice', async (importOriginal) => {
  const real = await importOriginal<typeof import('@/lib/liveVoice')>()
  return {
    ...real,
    useLiveComposer: (...args: Parameters<typeof real.useLiveComposer>) => {
      const live = real.useLiveComposer(...args)
      const status = fakeVoice.status as typeof live.snapshot.status | null
      if (!status) return live
      return {
        ...live,
        voiceActive: true,
        snapshot: { ...live.snapshot, status },
        status: status === 'connecting' ? 'Connecting voice…' : null,
        send: (text: string) => void fakeVoice.sent.push(text),
      }
    },
  }
})

// A fake interviewer standing in for server/interview.ts: every answer hits every key point, with
// no follow-ups, and the summary comes back at the end.
const kinds: string[] = []
beforeEach(() => {
  resetProgress()
  kinds.length = 0
  vi.stubGlobal('fetch', async (_url: string, init: { body: string }) => {
    const body = JSON.parse(init.body)
    kinds.push(body.kind)
    const must = (body.question?.keyPoints ?? []).filter((p: string) => !/^Watch out/.test(p))
    return {
      ok: true,
      json: async () =>
        body.kind === 'summary'
          ? {
              overall: 'A steady interview.',
              strengths: ['Clear structure'],
              improve: ['More depth'],
            }
          : {
              results: must.map(() => 'hit'),
              takeaway: '',
              follow_up: '',
              reply: body.last ? 'Great, that’s everything I had.' : 'Okay.',
            },
    }
  })
})
afterEach(() => vi.unstubAllGlobals())

test('a mock interview asks question after question with no scores, then assesses it at the end', async () => {
  const user = userEvent.setup()
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
    'Investment Banking',
    { drills: {}, starred: {} },
  )
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  const interview = () => within(screen.getByRole('region', { name: 'Interview' }))
  expect(interview().getByText(/^Hi, thanks for coming in\./)).toBeInTheDocument()
  expect(screen.getByText('1 of 8')).toBeInTheDocument()
  expect(screen.getByRole('textbox', { name: 'Your answer' })).toHaveAttribute(
    'placeholder',
    'Answer the interviewer',
  )

  for (let i = 0; i < 8; i++) {
    await user.type(screen.getByRole('textbox', { name: 'Your answer' }), `Answer ${i + 1}{Enter}`)
    // No scores while it runs
    if (i < 7) {
      expect(await screen.findByText(`${i + 2} of 8`)).toBeInTheDocument()
      expect(screen.queryByText(/\/10/)).not.toBeInTheDocument()
    }
  }

  // The assessment, and every answer saved like a drill
  expect(await screen.findByRole('heading', { name: 'Mock interview results' })).toBeInTheDocument()
  expect(screen.getByText('A steady interview.')).toBeInTheDocument()
  expect(
    within(screen.getByRole('region', { name: 'How it went' })).getByText('10.0/10'),
  ).toBeInTheDocument()
  expect(screen.getByText('Passed: this counts as a technical mock passed.')).toBeInTheDocument()
  // One heading level below the page's "AI Coach", and each answer opens its question
  expect(screen.getByRole('heading', { name: 'Mock interview results' }).tagName).toBe('H2')
  const rows = within(screen.getByRole('region', { name: 'Each question' })).getAllByRole('button')
  expect(rows).toHaveLength(8)
  expect(rows[0]).toHaveTextContent('Nailed It')
  await user.click(rows[0])
  expect(window.location.pathname).toMatch(/^\/questions\/[A-Z]+-\d+$/)
  expect(kinds.filter((k) => k === 'answer')).toHaveLength(8)
  expect(kinds.at(-1)).toBe('summary')
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  expect(Object.keys(saved.drills)).toHaveLength(8)
})

test('a follow-up answer counts toward the question: scored on both answers together', async () => {
  const user = userEvent.setup()
  vi.stubGlobal('fetch', async (_url: string, init: { body: string }) => {
    const body = JSON.parse(init.body)
    const must = (body.question?.keyPoints ?? []).filter((p: string) => !/^Watch out/.test(p))
    return {
      ok: true,
      json: async () =>
        body.kind === 'answer'
          ? {
              results: must.map(() => 'missed'),
              takeaway: 'Missed it.',
              follow_up: 'And what if the tax rate were zero?',
              reply: 'And what if the tax rate were zero?',
            }
          : { results: must.map(() => 'hit'), takeaway: '', reply: 'Okay.' },
    }
  })
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick', difficulty: 'advanced' },
    'Investment Banking',
    { drills: {}, starred: {} },
  )
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  await user.type(screen.getByRole('textbox', { name: 'Your answer' }), 'Not sure.{Enter}')
  expect(await screen.findByText('And what if the tax rate were zero?')).toBeInTheDocument()
  await user.type(screen.getByRole('textbox', { name: 'Your answer' }), 'Then no shield.{Enter}')
  expect(await screen.findByText('2 of 8')).toBeInTheDocument()
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  expect(saved.mocks[m.id].rounds[0].answers[0].score).toBe(10)
})

test('a running interview keeps setup collapsed without losing the recorded conversation', async () => {
  const user = userEvent.setup()
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
    'Investment Banking',
    { drills: {}, starred: {} },
  )
  m.setupTurns = [{ from: 'student', text: 'Set up a technical interview for this check.' }]
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  const setup = screen.getByText('Set up a technical interview for this check.')
  expect(setup).not.toBeVisible()
  expect(screen.getByRole('textbox', { name: 'Your answer' })).toBeVisible()
  expect(
    within(screen.getByRole('region', { name: 'Interview' })).getByText(
      /^Hi, thanks for coming in\./,
    ),
  ).toBeVisible()
  await user.click(screen.getByText('Show interview setup'))
  expect(setup).toBeVisible()
  await user.click(screen.getByText('Show interview setup'))
  expect(setup).not.toBeVisible()
})

// A fake interviewer that records every request and answers with `reply(body)`.
function interviewer(reply: (body: Record<string, any>, must: string[]) => object = () => ({})) {
  const bodies: Record<string, any>[] = []
  vi.stubGlobal('fetch', async (_url: string, init: { body: string }) => {
    const body = JSON.parse(init.body)
    bodies.push(body)
    const must = (body.question?.keyPoints ?? []).filter((p: string) => !/^Watch out/.test(p))
    return {
      ok: true,
      json: async () =>
        body.kind === 'summary'
          ? { overall: 'Fine.', strengths: [], improve: [] }
          : {
              results: must.map(() => 'hit'),
              takeaway: '',
              // A follow-up's reply has no follow-up of its own
              ...(body.kind === 'answer' && { follow_up: '' }),
              reply: 'Okay.',
              ...reply(body, must),
            },
    }
  })
  return bodies
}
const empty = { drills: {}, starred: {} }
const answerBox = () => screen.getByRole('textbox', { name: 'Your answer' })
const clock = () => screen.getByRole('timer', { name: 'Time on this answer' })

test('the answer clock runs against the limit: grey, amber past three quarters, red past it, and restarts on the next question', async () => {
  vi.useFakeTimers({ toFake: ['setInterval', 'clearInterval', 'Date'] })
  try {
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime })
    interviewer()
    const m = startMock(
      { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
      'Investment Banking',
      empty,
    )
    saveMock(m)
    render(<InterviewRunner id={m.id} onNew={() => {}} />)
    expect(clock()).toHaveTextContent('0:00 / 2:00')
    expect(clock()).toHaveClass('text-muted')
    act(() => void vi.advanceTimersByTime(91_000))
    expect(clock()).toHaveTextContent('1:31 / 2:00')
    expect(clock()).toHaveClass('text-shaky')
    act(() => void vi.advanceTimersByTime(30_000))
    expect(clock()).toHaveTextContent('2:01 / 2:00')
    expect(clock()).toHaveClass('text-weak')

    await user.type(answerBox(), 'Short answer{Enter}')
    expect(await screen.findByText('2 of 8')).toBeInTheDocument()
    expect(clock()).toHaveTextContent('0:00 / 2:00')
    expect(mockById(m.id)!.current!.at).toBeGreaterThan(m.startedAt)
  } finally {
    vi.useRealTimers()
  }
})

test('a Coffee chat’s clock is 90 seconds, and its requests carry the format', async () => {
  const user = userEvent.setup()
  const bodies = interviewer()
  const m = startMock(
    {
      ...DEFAULT_SETUP,
      mix: 'behavioral',
      format: 'coffee-chat',
      count: 4,
      difficulty: 'standard',
    },
    'Investment Banking',
    empty,
  )
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  expect(clock()).toHaveTextContent('0:00 / 1:30')
  expect(screen.getByText('1 of 4')).toBeInTheDocument()
  await user.type(answerBox(), 'I study finance.{Enter}')
  expect(await screen.findByText('2 of 4')).toBeInTheDocument()
  expect(bodies[0]).toMatchObject({ kind: 'answer', format: 'coffee-chat' })
  expect(bodies[0].long).toBeUndefined()
  // The script goes in order: yourself, then why the firm
  expect(screen.getByText(/Why our firm\?/)).toBeInTheDocument()
})

test('an answer that runs long makes the interviewer cut in and fails its delivery; a short one does not', async () => {
  const user = userEvent.setup()
  const bodies = interviewer((body) =>
    body.long ? { delivery: 'fail', reply: 'Let me stop you there. Okay.' } : { delivery: 'pass' },
  )
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
    'Investment Banking',
    empty,
  )
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  await user.click(answerBox())
  await user.paste('word '.repeat(430))
  await user.keyboard('{Enter}')
  expect(await screen.findByText(/^Let me stop you there\./)).toBeInTheDocument()
  expect(bodies[0].long).toBe(true)
  // Every key point hit, but badly built: Almost There, not Nailed It
  expect(mockById(m.id)!.rounds[0].answers[0]).toMatchObject({ score: 9, delivery: 'fail' })

  await user.type(answerBox(), 'A short one.{Enter}')
  expect(await screen.findByText('3 of 8')).toBeInTheDocument()
  expect(bodies[1].long).toBeUndefined()
  expect(mockById(m.id)!.rounds[0].answers[1]).toMatchObject({ score: 10, delivery: 'pass' })
})

test('typed answers past the limit fail on length even when the AI is unavailable', async () => {
  const user = userEvent.setup()
  vi.stubGlobal('fetch', async () => ({ ok: false }))
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
    'Investment Banking',
    empty,
  )
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  await user.click(answerBox())
  await user.paste('revenue '.repeat(430))
  await user.keyboard('{Enter}')
  expect(await screen.findByText('2 of 8')).toBeInTheDocument()
  expect(mockById(m.id)!.rounds[0].answers[0].delivery).toBe('fail')
})

test('delivery is kept per answer, shown in the results and sent in the summary; a reply without one still scores on content', async () => {
  const user = userEvent.setup()
  let n = 0
  const bodies = interviewer((body) => {
    if (body.kind !== 'answer') return {}
    // The first answer is badly built; the second reply has no delivery verdict at all
    return n++ === 0 ? { delivery: 'fail', takeaway: '' } : {}
  })
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', count: 2, difficulty: 'standard' },
    'Investment Banking',
    empty,
  )
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  await user.type(answerBox(), 'First.{Enter}')
  expect(await screen.findByText('2 of 2')).toBeInTheDocument()
  await user.type(answerBox(), 'Second.{Enter}')
  expect(await screen.findByRole('heading', { name: 'Mock interview results' })).toBeInTheDocument()
  const answers = mockById(m.id)!.rounds[0].answers
  expect(answers[0]).toMatchObject({ score: 9, delivery: 'fail' })
  expect(answers[1].score).toBe(10)
  expect(answers[1].delivery).toBeUndefined()
  expect(bodies.at(-1)).toMatchObject({
    kind: 'summary',
    answers: [
      expect.objectContaining({ delivery: 'fail' }),
      expect.not.objectContaining({ delivery: expect.anything() }),
    ],
  })
  const rows = within(screen.getByRole('region', { name: 'Each question' })).getAllByRole('button')
  expect(rows[0]).toHaveTextContent('Almost There')
  expect(rows[0]).toHaveTextContent('Poorly built')
  expect(rows[1]).toHaveTextContent('Nailed It')
  // Saved like a drill, with its delivery
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  expect(
    Object.values(saved.drills as Record<string, { attempts: { delivery?: string }[] }>)
      .flatMap((d) => d.attempts)
      .map((a) => a.delivery),
  ).toEqual(['fail', undefined])
})

test('a follow-up keeps the first answer’s delivery cap', async () => {
  const user = userEvent.setup()
  interviewer((body, must) =>
    body.kind === 'answer'
      ? { results: must.map(() => 'missed'), delivery: 'fail', follow_up: 'And if rates rose?' }
      : {},
  )
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick', difficulty: 'advanced' },
    'Investment Banking',
    empty,
  )
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  await user.type(answerBox(), 'Not sure.{Enter}')
  expect(await screen.findByText('And if rates rose?')).toBeInTheDocument()
  await user.type(answerBox(), 'Then it falls.{Enter}')
  expect(await screen.findByText('2 of 8')).toBeInTheDocument()
  expect(mockById(m.id)!.rounds[0].answers[0]).toMatchObject({ score: 9, delivery: 'fail' })
})

test('follow-ups are allowed past the easy questions, never at Standard, and always for a Resume story', async () => {
  const cases = [
    ['adaptive', 'easy', false],
    ['adaptive', 'medium', true],
    ['adaptive', 'hard', true],
    ['standard', 'easy', false],
    ['advanced', 'hard', true],
  ] as const
  for (const [difficulty, target, expected] of cases) {
    cleanup()
    resetProgress()
    const bodies = interviewer()
    const m = startMock(
      { ...DEFAULT_SETUP, mix: 'technical', length: 'quick', difficulty },
      'Investment Banking',
      empty,
    )
    m.target = target
    saveMock(m)
    render(<InterviewRunner id={m.id} onNew={() => {}} />)
    await userEvent.setup().type(answerBox(), 'Answer{Enter}')
    await screen.findByText('2 of 8')
    expect(bodies[0].followUps, `${difficulty} at ${target}`).toBe(expected)
  }

  cleanup()
  resetProgress()
  const bodies = interviewer((body) =>
    body.kind === 'answer' ? { follow_up: 'Why that firm?' } : {},
  )
  const story = startMock(
    {
      ...DEFAULT_SETUP,
      mix: 'behavioral',
      format: 'resume-story',
      count: 1,
      difficulty: 'standard',
    },
    'Investment Banking',
    empty,
  )
  saveMock(story)
  render(<InterviewRunner id={story.id} onNew={() => {}} />)
  await userEvent.setup().type(answerBox(), 'I started in accounting.{Enter}')
  expect(await screen.findByText('Why that firm?')).toBeInTheDocument()
  expect(bodies[0]).toMatchObject({ followUps: true, format: 'resume-story' })
})

test('a Superday breaks between rounds instead of ending after the first', async () => {
  const user = userEvent.setup()
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'superday' },
    'Investment Banking',
    { drills: {}, starred: {} },
  )
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  for (let i = 0; i < 6; i++)
    await user.type(screen.getByRole('textbox', { name: 'Your answer' }), `Answer ${i + 1}{Enter}`)
  const between = await screen.findByRole('region', { name: 'Between rounds' })
  expect(mockById(m.id)?.done).toBeFalsy()
  expect(kinds).not.toContain('summary')
  // A round's result is its band, never a number
  expect(within(between).getByText('Nailed It')).toBeInTheDocument()
  expect(within(between).queryByText(/\/10/)).not.toBeInTheDocument()

  await user.click(within(between).getByRole('button', { name: 'Start round 2' }))
  await user.click(screen.getByRole('button', { name: 'End interview' }))
  const howItWent = within(await screen.findByRole('region', { name: 'How it went' }))
  // Only the whole mock's average is a number
  expect(howItWent.getByText('10.0/10')).toBeInTheDocument()
  expect(howItWent.getByText(/Round 1: Nailed It · Round 2: —$/)).toBeInTheDocument()
})

test('the closing assessment opens the results with its first words and is written out there', async () => {
  const user = userEvent.setup()
  const answering = globalThis.fetch
  const summary = { overall: 'A steady interview.', strengths: ['Structure'], improve: ['Depth'] }
  // The summary as the server sends it while it is written (server/request.ts), a line at a time.
  let write!: (line: object) => void
  let asked = false
  vi.stubGlobal('fetch', async (url: string, init: { body: string; headers: object }) => {
    if (JSON.parse(init.body).kind !== 'summary') return answering(url, init as RequestInit)
    asked = 'Accept' in init.headers
    return new Response(
      new ReadableStream({
        start(controller) {
          write = (line) => {
            controller.enqueue(new TextEncoder().encode(`${JSON.stringify(line)}\n`))
            if ('done' in line) controller.close()
          }
        },
      }),
      { headers: { 'Content-Type': 'application/x-ndjson' } },
    )
  })
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
    'Investment Banking',
    { drills: {}, starred: {} },
  )
  saveMock(m)
  render(<InterviewRunner id={m.id} onNew={() => {}} />)
  for (let i = 0; i < 8; i++) {
    await user.type(screen.getByRole('textbox', { name: 'Your answer' }), `Answer ${i + 1}{Enter}`)
    if (i < 7) await screen.findByText(`${i + 2} of 8`)
  }
  // Until its first words, the interview stays: the interviewer's closing line is still on screen.
  await vi.waitFor(() => expect(asked).toBe(true))
  expect(screen.getByRole('region', { name: 'Interview' })).toBeInTheDocument()
  write({ text: 'A steady' })
  // The results, already passed, with the assessment as far as it is written.
  const went = within(await screen.findByRole('region', { name: 'How it went' }))
  expect(went.getByRole('status', { name: 'Writing the assessment' })).toHaveTextContent('A steady')
  // The answer box went with the interview: focus is on the results' title, not lost.
  expect(screen.getByRole('heading', { name: 'Mock interview results' })).toHaveFocus()
  expect(went.getByText('Passed: this counts as a technical mock passed.')).toBeInTheDocument()
  expect(mockById(m.id)?.done).toBeFalsy()
  write({ text: ' interview.' })
  await vi.waitFor(() => expect(went.getByRole('status')).toHaveTextContent('A steady interview.'))
  // Finished: the same words stay, now saved, with the two lists.
  write({ done: summary })
  expect(await went.findByText('Structure')).toBeInTheDocument()
  expect(went.getByText('A steady interview.')).toBeInTheDocument()
  expect(went.queryByRole('status')).not.toBeInTheDocument()
  expect(mockById(m.id)).toMatchObject({ done: true, summary })
})

test('while voice connects, Send waits and keeps the typed answer; once live, it goes to the interviewer', async () => {
  const user = userEvent.setup()
  const m = startMock(
    { ...DEFAULT_SETUP, mix: 'technical', length: 'quick' },
    'Investment Banking',
    empty,
  )
  saveMock(m)
  fakeVoice.status = 'connecting'
  fakeVoice.sent = []
  try {
    const { rerender } = render(<InterviewRunner id={m.id} onNew={() => {}} />)
    // The call's own line says why; with voice on, mute and end stand where Send was.
    expect(screen.getByText('Connecting voice…').closest('[role="status"]')).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'Send' })).not.toBeInTheDocument()
    await user.type(answerBox(), 'Revenue first.{Enter}')
    expect(answerBox()).toHaveValue('Revenue first.')
    expect(fakeVoice.sent).toEqual([])

    fakeVoice.status = 'listening'
    rerender(<InterviewRunner id={m.id} onNew={() => {}} />)
    await user.type(answerBox(), '{Enter}')
    expect(fakeVoice.sent).toEqual(['Revenue first.'])
    expect(answerBox()).toHaveValue('')
  } finally {
    fakeVoice.status = null
  }
})
