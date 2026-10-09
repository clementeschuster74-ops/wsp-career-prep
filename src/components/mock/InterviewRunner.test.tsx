import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { DEFAULT_SETUP, startMock } from '@/data/mock'
import { resetProgress, saveMock } from '@/data/progress'
import { InterviewRunner } from './InterviewRunner'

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
  render(<InterviewRunner id={m.id} onExit={() => {}} onNew={() => {}} />)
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
  // One heading level below the page's "AI Coach", and each answer opens its question
  expect(screen.getByRole('heading', { name: 'Mock interview results' }).tagName).toBe('H2')
  const rows = within(screen.getByRole('region', { name: 'Each question' })).getAllByRole('button')
  expect(rows).toHaveLength(8)
  expect(rows[0]).toHaveTextContent('10.0/10')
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
  render(<InterviewRunner id={m.id} onExit={() => {}} onNew={() => {}} />)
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
  render(<InterviewRunner id={m.id} onExit={() => {}} onNew={() => {}} />)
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
