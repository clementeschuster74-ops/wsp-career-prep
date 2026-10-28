import { cleanup, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import {
  mockTitle,
  recordDrill,
  saveMock,
  resetProgress,
  toggleStar,
  type MockInterview,
} from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { DEFAULT_SETUP, setupLine, startMock, type MockSetup } from '@/data/mock'
import { openMockSetup } from '@/lib/coachMode'
import { mockListUrl } from '@/lib/routes'
import { setRole, useRole } from '@/lib/role'
import { MockHome } from './MockHome'
import { MockInterviews } from './MockInterviews'

// The read-aloud, as a spy (jsdom has no speech).
const voice = vi.hoisted(() => ({ speaking: false, say: vi.fn(), hush: vi.fn() }))
vi.mock('@/lib/speech', async (original) => ({
  ...(await original<typeof import('@/lib/speech')>()),
  useVoice: () => voice,
}))

beforeEach(() => {
  voice.say.mockClear()
  resetProgress()
  window.history.replaceState(null, '', '/mock-interviews')
})

// The app's role setting, shown next to the page so a test can check it didn't change.
function Page() {
  return (
    <>
      <MockInterviews />
      <p data-testid="app-role">{useRole()}</p>
    </>
  )
}

const card = () => within(screen.getByRole('dialog'))
const thread = () => within(screen.getByRole('region', { name: 'Set up a mock interview' }))

// The catalog's buttons, in order (suggestions from the student's record come first).
const catalog = () => screen.getAllByRole('button', { name: /min|round/ })

// A heavy full render: 15s, since it passes in ~2s alone but overruns 5s when the whole suite shares the CPU
test('All interviews: recommendations from your record first, then the role’s, with a search', async () => {
  const user = userEvent.setup()
  toggleStar(questionByNumber('ACC-5')!.id)
  render(<MockHome />)
  expect(screen.getByRole('heading', { level: 1, name: 'All interviews' })).toBeInTheDocument()
  // Nothing drilled yet: starred, and the always-asked questions not tried
  expect(catalog()[0]).toHaveAccessibleName(/^Your starred questions/)
  expect(
    screen.getByRole('button', { name: /^Always-asked questions you haven’t tried/ }),
  ).toBeInTheDocument()
  expect(
    screen.queryByRole('button', { name: /^Strengthen your weak areas/ }),
  ).not.toBeInTheDocument()
  // A card is its title and how long it runs (no description, no level)
  expect(screen.getByRole('button', { name: /^First round/ })).toHaveTextContent('25–30 min')
  expect(screen.getByRole('button', { name: /^First round/ })).not.toHaveTextContent(/Adaptive/)
  await user.type(screen.getByRole('searchbox', { name: 'Find an interview' }), 'no-such-format')
  expect(screen.getByRole('status')).toHaveTextContent('No interviews match')
  await user.clear(screen.getByRole('searchbox', { name: 'Find an interview' }))
  await user.type(screen.getByRole('searchbox', { name: 'Find an interview' }), 'LBO fundamentals')
  expect(screen.getByRole('button', { name: /^LBO fundamentals/ })).toBeVisible()
  expect(screen.queryByRole('button', { name: /^First round/ })).not.toBeInTheDocument()
}, 15_000)

test('switching the role changes the catalog', () => {
  setRole('Private Equity')
  render(<MockHome />)
  expect(screen.getByRole('button', { name: /^LBO technical/ })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /^Deal walkthrough/ })).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: /^Technical screen/ })).not.toBeInTheDocument()
})

test('Coffee chat and Resume story are cards for every role, with their own timing', () => {
  for (const role of ['Investment Banking', 'Private Equity', 'Sales & Trading'] as const) {
    setRole(role)
    const { unmount } = render(<MockHome />)
    expect(screen.getByRole('button', { name: /^Coffee chat/ })).toHaveTextContent(
      '10 min · 4 questions',
    )
    expect(screen.getByRole('button', { name: /^Resume story/ })).toHaveTextContent(
      '5 min · 1 question',
    )
    // Neither counts toward Ready, so no pass status
    expect(screen.getByRole('button', { name: /^Coffee chat/ })).not.toHaveTextContent(/Pass/)
    unmount()
  }
})

test('each card shows its last result as a band dot, and the three kinds that count a trophy for where their pass stands', () => {
  const ib = 'Investment Banking'
  const finish = (from: string, setup: Partial<MockSetup>, score: number, n: number) => {
    const m = startMock({ ...DEFAULT_SETUP, ...setup, from }, ib, { drills: {}, starred: {} })
    m.done = true
    m.current = undefined
    m.rounds[0].answers = Array.from({ length: n }, () => ({
      number: 'ACC-5',
      asked: 'q',
      score,
      takeaway: '',
    }))
    saveMock(m)
  }
  render(<MockHome />)
  const text = (name: RegExp) => screen.getByRole('button', { name }).textContent
  const dot = (name: RegExp) =>
    screen.getByRole('button', { name }).querySelector('svg[viewBox="0 0 16 16"]')
  const trophy = (name: RegExp) =>
    screen.getByRole('button', { name }).querySelector('.lucide-trophy')
  // Not tried: no dot and no words for it; a kind that counts has its trophy, muted until passed
  expect(text(/^Coffee chat/)).not.toContain('Not tried')
  expect(dot(/^Coffee chat/)).toBeNull()
  expect(trophy(/^Coffee chat/)).toBeNull()
  expect(text(/^Behavioral & fit/)).toContain('pass: Not yet')
  expect(text(/^Behavioral & fit/)).not.toContain('Pass: Not yet')
  expect(trophy(/^Behavioral & fit/)).not.toHaveClass('text-progress')
  cleanup()

  finish('coffee-chat', { mix: 'behavioral', format: 'coffee-chat', count: 4 }, 10, 4)
  finish('behavioral', { mix: 'behavioral', count: 8 }, 8, 8)
  finish('first-round', { mix: 'full', count: 11 }, 3, 3)
  render(<MockHome />)
  // A format shows its band only; a behavioral mock passes when 75% are Almost There or better
  expect(text(/^Coffee chat/)).toContain('last: Nailed It')
  expect(dot(/^Coffee chat/)).not.toBeNull()
  expect(trophy(/^Coffee chat/)).toBeNull()
  expect(text(/^Behavioral & fit/)).toContain('last: Almost There')
  expect(text(/^Behavioral & fit/)).toContain('passed')
  expect(trophy(/^Behavioral & fit/)).toHaveClass('text-progress')
  // A Coffee chat never counted as the behavioral mock
  expect(text(/^First round/)).toContain('last: Shaky')
  expect(text(/^Technical screen/)).toContain('pass: Not yet')
  expect(dot(/^Technical screen/)).toBeNull()
})

test('a Coffee chat opens at its confirmation, runs a fixed script, and any change makes it a standard interview', async () => {
  const user = userEvent.setup()
  const { rerender } = render(<MockHome />)
  await user.click(screen.getByRole('button', { name: /^Coffee chat/ }))
  rerender(<Page />)
  expect(
    thread().getByText(
      /^Here’s your interview: Coffee chat, 4 questions \(10 min\), about 90 seconds an answer\. Feedback comes at the end\.$/,
    ),
  ).toBeInTheDocument()
  await user.click(card().getByRole('button', { name: 'Start interview' }))
  const started = Object.values(JSON.parse(localStorage.getItem('question-progress') ?? '{}').mocks)
  expect(started).toHaveLength(1)
  const [chat] = started as MockInterview[]
  expect(chat.setup).toMatchObject({ format: 'coffee-chat', from: 'coffee-chat', count: 4 })
  expect(mockTitle(chat)).toBe('Coffee chat')
  expect(chat.current).toMatchObject({ number: 'BEH-2' })
})

test('adjusting a Resume story drops the format and the card it came from', async () => {
  const user = userEvent.setup()
  const { rerender } = render(<MockHome />)
  await user.click(screen.getByRole('button', { name: /^Resume story/ }))
  rerender(<Page />)
  await user.click(card().getByRole('button', { name: /^Adjust setup/ }))
  await user.click(card().getByRole('button', { name: /^Difficulty/ }))
  await user.click(card().getByRole('button', { name: /^Advanced/ }))
  await user.click(card().getByRole('button', { name: 'Start interview' }))
  const [m] = Object.values(
    JSON.parse(localStorage.getItem('question-progress') ?? '{}').mocks,
  ) as MockInterview[]
  expect(m.setup.format).toBeUndefined()
  expect(m.setup.from).toBeUndefined()
  expect(m.setup.difficulty).toBe('advanced')
})

test('weak areas: low scores bring a weak-areas interview and a tune-up on the weakest topics', () => {
  for (const n of ['ACC-1', 'ACC-2'])
    recordDrill(questionByNumber(n)!.id, {
      verdict: 'needs-work',
      points: ['missed', 'missed', 'partial'],
    })
  render(<MockHome />)
  expect(catalog()[0]).toHaveAccessibleName(/^Strengthen your weak areas/)
  expect(screen.getByRole('button', { name: /^Accounting tune-up/ })).toBeInTheDocument()
  expect(
    screen.queryByRole('button', { name: /^Always-asked questions you haven’t tried/ }),
  ).not.toBeInTheDocument()
})

test('a custom interview: one question at a time in a card, each answer kept in the thread', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/mock-interviews/new')
  const { rerender } = render(<Page />)
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Set up a mock interview')

  // The role comes from the app's setting, so the first question is what to practice. No greeting
  // and no message the student didn't send: the question is only in its card.
  expect(thread().queryByText(/set up/)).not.toBeInTheDocument()
  expect(card().getByText('What kind of interview would you like to run?')).toBeInTheDocument()
  expect(screen.getAllByText('What kind of interview would you like to run?')).toHaveLength(1)
  // An option's number is for a keyboard: bare (no box), and gone on a touch screen
  expect(card().getByText('1')).toHaveClass('pointer-coarse:hidden')
  expect(card().getByText('1')).not.toHaveClass('bg-row')
  expect(screen.getByRole('textbox', { name: 'Message the coordinator' })).toHaveAttribute(
    'placeholder',
    'Describe the mock you want',
  )
  // On a phone the card and the composer swap places ("Type instead" / "Show choices")
  expect(screen.getByRole('button', { name: 'Type instead' })).toHaveAttribute(
    'aria-expanded',
    'false',
  )
  await user.click(screen.getByRole('button', { name: 'Type instead' }))
  expect(
    screen.getByRole('textbox', { name: 'Message the coordinator' }).closest('.mock-dock'),
  ).toHaveAttribute('data-own-words', 'true')
  expect(screen.getByRole('button', { name: 'Show choices' })).toHaveAttribute(
    'aria-expanded',
    'true',
  )
  await user.click(screen.getByRole('button', { name: 'Show choices' }))
  await waitFor(() => expect(card().getByRole('button', { name: /^Full interview/ })).toHaveFocus())
  // It can still be changed for this interview, through Adjust setup
  await user.click(card().getByRole('button', { name: /^Focus on specific topics/ }))
  expect(card().getByText('Which topics should I focus on?')).toBeInTheDocument()
  expect(card().getByRole('button', { name: 'Done' })).toBeDisabled()
  await user.click(card().getByRole('button', { name: /^LBO \/ Sponsors/ }))
  await user.click(card().getByRole('button', { name: 'Done' }))

  // Skip takes the recommended default
  expect(card().getByText('How challenging should I make it?')).toBeInTheDocument()
  // The recommendation is in the card ("(recommended)"), not a paragraph above it
  expect(thread().queryByText(/I’d recommend/)).not.toBeInTheDocument()
  await user.click(card().getByRole('button', { name: 'Skip' }))
  expect(thread().getByText('Skipped: Adaptive')).toBeInTheDocument()

  expect(card().getByText('Ready to begin?')).toBeInTheDocument()
  expect(
    thread().getByText(
      /a technical-heavy Investment Banking interview on LBO \/ Sponsors, about 15 questions, adaptive difficulty\. Feedback comes at the end\./,
    ),
  ).toBeInTheDocument()

  // Adjust asks what to change, re-asks that one, then confirms again
  await user.click(card().getByRole('button', { name: /^Adjust setup/ }))
  await user.click(card().getByRole('button', { name: /^Role/ }))
  expect(card().getAllByRole('button')[0]).toHaveTextContent(
    'Investment Banking(your current role)',
  )
  await user.click(card().getByRole('button', { name: /^Private Equity/ }))
  expect(thread().getByText(/a technical-heavy Private Equity interview/)).toBeInTheDocument()
  await user.click(card().getByRole('button', { name: /^Adjust setup/ }))
  await user.click(card().getByRole('button', { name: /^Length/ }))
  await user.click(card().getByRole('button', { name: /^Quick round/ }))
  expect(thread().getByText(/about 8 questions, adaptive difficulty/)).toBeInTheDocument()

  // Starting turns the screen into the interview, with the setup above it
  await user.click(card().getByRole('button', { name: /^Start interview/ }))
  rerender(<Page />)
  expect(window.location.pathname).toMatch(/^\/mock-interviews\/(?!new)/)
  const interview = within(screen.getByRole('region', { name: 'Interview' }))
  expect(interview.getByText('Show interview setup')).toBeVisible()
  expect(interview.getByText(/^Private Equity it is\./)).not.toBeVisible()
  await user.click(interview.getByText('Show interview setup'))
  expect(interview.getByText(/^Private Equity it is\./)).toBeVisible()
  // The role was for this interview only
  expect(screen.getByTestId('app-role')).toHaveTextContent('Investment Banking')
})

// The mocks saved so far
const saved = () =>
  Object.values(
    JSON.parse(localStorage.getItem('question-progress') ?? '{}').mocks,
  ) as MockInterview[]

test('a fixed list opens at its confirmation; difficulty keeps the list, and the interview asks only its questions', async () => {
  const user = userEvent.setup()
  window.history.replaceState(
    null,
    '',
    mockListUrl('Valuation drills', ['VAL-3', 'BEH-1', 'NO-SUCH-9', 'ACC-1', 'VAL-3']),
  )
  render(<Page />)
  expect(card().getByText('Ready to begin?')).toBeInTheDocument()
  expect(
    thread().getByText(
      /^Here’s your interview: “Valuation drills” for Investment Banking, all 3 questions, adaptive difficulty\. Feedback comes at the end\./,
    ),
  ).toBeInTheDocument()

  await user.click(card().getByRole('button', { name: /^Adjust setup/ }))
  expect(card().getByText('What do you want to change?')).toBeInTheDocument()
  await user.click(card().getByRole('button', { name: /^Difficulty/ }))
  await user.click(card().getByRole('button', { name: /^Advanced/ }))
  expect(
    thread().getByText(
      /“Valuation drills” for Investment Banking, all 3 questions, advanced difficulty/,
    ),
  ).toBeInTheDocument()

  await user.click(card().getByRole('button', { name: 'Start interview' }))
  const [m] = saved()
  expect(m.setup.list).toEqual({ name: 'Valuation drills', numbers: ['VAL-3', 'BEH-1', 'ACC-1'] })
  expect(mockTitle(m)).toBe('Valuation drills')
  // The behavioral warm-up first
  expect(m.current?.number).toBe('BEH-1')
})

test('changing how many questions a list asks makes it a standard interview', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', mockListUrl('Valuation drills', ['VAL-3', 'ACC-1']))
  render(<Page />)
  await user.click(card().getByRole('button', { name: /^Adjust setup/ }))
  await user.click(card().getByRole('button', { name: /^Length/ }))
  await user.click(card().getByRole('button', { name: /^Quick round/ }))
  expect(thread().getByText(/about 8 questions, adaptive difficulty/)).toBeInTheDocument()
  await user.click(card().getByRole('button', { name: 'Start interview' }))
  expect(saved()[0].setup.list).toBeUndefined()
})

test('a list link with no known question opens the usual setup', () => {
  window.history.replaceState(null, '', mockListUrl('Nothing', ['NO-SUCH-9']))
  render(<Page />)
  expect(card().getByText('What kind of interview would you like to run?')).toBeInTheDocument()
})

test('in their own words, a list keeps its questions and is not sent to the AI', async () => {
  const user = userEvent.setup()
  const fetch = vi.fn(async () => ({
    ok: true,
    json: async () => ({
      role: 'unchanged',
      mix: 'unchanged',
      topics_changed: false,
      topics: [],
      difficulty: 'advanced',
      length: 'unchanged',
      source: 'unchanged',
      all_of_list: false,
      start: false,
      reply: 'Tougher, got it.',
      note: '',
    }),
  }))
  vi.stubGlobal('fetch', fetch)
  window.history.replaceState(null, '', mockListUrl('Valuation drills', ['VAL-3', 'ACC-1']))
  render(<Page />)
  await user.type(
    screen.getByRole('textbox', { name: 'Message the coordinator' }),
    'make it tougher{Enter}',
  )
  expect(await thread().findByText(/Tougher, got it\./)).toBeInTheDocument()
  const body = JSON.parse(
    (fetch.mock.calls[0] as unknown as [string, RequestInit])[1].body as string,
  )
  expect(body.setup).toMatchObject({ count: 2, whole: true })
  expect(body.setup).not.toHaveProperty('list')
  expect(
    thread().getByText(
      /“Valuation drills” for Investment Banking, all 2 questions, advanced difficulty/,
    ),
  ).toBeInTheDocument()
})

test('keyboard: number keys pick an option', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/mock-interviews/new')
  render(<Page />)
  await user.keyboard('2')
  expect(thread().getByText('Technical-heavy, got it.')).toBeInTheDocument()
  expect(card().getByText('How challenging should I make it?')).toBeInTheDocument()
})

test('keyboard: after Enter picks, focus moves to the next question, then Start', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/mock-interviews/new')
  render(<Page />)
  await user.keyboard('{Enter}')
  expect(card().getByText('How challenging should I make it?')).toBeInTheDocument()
  expect(card().getByRole('button', { name: /^Adaptive/ })).toHaveFocus()
  await user.keyboard('{Enter}')
  expect(card().getByRole('button', { name: /^Start interview/ })).toHaveFocus()
})

test('keyboard: starting the interview moves focus to the answer box, not the page', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/mock-interviews/new')
  render(<Page />)
  await user.keyboard('2')
  await user.keyboard('1')
  expect(card().getByText('Ready to begin?')).toBeInTheDocument()
  await user.keyboard('1')
  expect(await screen.findByRole('region', { name: 'Interview' })).toBeInTheDocument()
  expect(screen.getByRole('textbox', { name: 'Your answer' })).toHaveFocus()
})

test('in their own words: the coordinator applies what they said and moves on', async () => {
  const user = userEvent.setup()
  vi.stubGlobal('fetch', async () => ({
    ok: true,
    json: async () => ({
      role: 'Private Equity',
      mix: 'technical',
      topics_changed: true,
      topics: ['LBO / Sponsors'],
      difficulty: 'advanced',
      length: 'quick',
      source: 'unchanged',
      all_of_list: false,
      start: false,
      reply: 'A tough 20-minute LBO round, got it.',
      note: '',
    }),
  }))
  window.history.replaceState(null, '', '/mock-interviews/new')
  render(<Page />)
  await user.type(
    screen.getByRole('textbox', { name: 'Message the coordinator' }),
    'a tough 20 minute LBO round for PE{Enter}',
  )
  expect(await thread().findByText(/A tough 20-minute LBO round, got it\./)).toBeInTheDocument()
  expect(
    thread().getByText(
      /a technical-heavy Private Equity interview on LBO \/ Sponsors, about 8 questions, advanced difficulty/,
    ),
  ).toBeInTheDocument()
  expect(card().getByText('Ready to begin?')).toBeInTheDocument()
})

test('when the AI is unavailable it says so and asks the same question again', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/mock-interviews/new')
  render(<Page />)
  // Something else moves to the composer to answer in your own words
  await user.click(card().getByRole('button', { name: 'Something else' }))
  const composer = screen.getByRole('textbox', { name: 'Message the coordinator' })
  await waitFor(() => expect(composer).toHaveFocus())
  await user.type(composer, 'quant trading{Enter}')
  expect(await thread().findByText(/I couldn’t follow that/)).toBeInTheDocument()
  expect(card().getByText('What kind of interview would you like to run?')).toBeInTheDocument()
})

test('a suggested interview skips to the confirmation, with a way out', async () => {
  const user = userEvent.setup()
  const { rerender } = render(<MockHome />)
  await user.click(screen.getByRole('button', { name: /^Technical screen/ }))
  rerender(<Page />)
  expect(thread().queryByText('Let’s do the technical screen interview.')).not.toBeInTheDocument()
  // One short sentence (what, how many, how long, how hard), with no description of it
  expect(
    thread().getByText(
      /^Here’s your interview: Technical screen, about 8 questions \(20 min\), standard difficulty\. Feedback comes at the end\.$/,
    ),
  ).toBeInTheDocument()
  expect(thread().queryByText(/A concentrated technical interview/)).not.toBeInTheDocument()
  expect(card().getByText('Ready to begin?')).toBeInTheDocument()
  expect(card().getByRole('button', { name: /^Adjust setup/ })).toBeInTheDocument()
  expect(card().getByRole('button', { name: 'Something else' })).toBeInTheDocument()
})

test('choosing Advanced persists advanced difficulty while retaining the standard interview length', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/mock-interviews/new')
  render(<Page />)
  await user.click(card().getByRole('button', { name: /^Technical-heavy/ }))
  await user.click(card().getByRole('button', { name: /^Advanced/ }))
  await user.click(card().getByRole('button', { name: 'Start interview' }))
  const saved = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
  const [interview] = Object.values(saved.mocks) as {
    setup: { difficulty: string; length: string }
    target: string
  }[]
  expect(interview.setup).toMatchObject({ difficulty: 'advanced', length: 'interview' })
  expect(interview.target).toBe('hard')
  expect(mockTitle(interview as MockInterview)).toBe('Technical · Standard length')
  expect(setupLine((interview as MockInterview).setup as MockSetup)).toBe(
    'Technical · Advanced · Standard length',
  )
})

test('a first message from the AI Coach start screen goes to the coordinator as it opens', async () => {
  window.history.replaceState(null, '', '/mock-interviews')
  openMockSetup(undefined, 'a quick LBO round')
  render(<Page />)
  expect(window.location.pathname).toBe('/mock-interviews/new')
  expect(thread().getByText('a quick LBO round')).toBeInTheDocument()
  // No AI here: it says so plainly, and the setup question stays open
  expect(await thread().findByText(/I couldn’t follow that/)).toBeInTheDocument()
  expect(card().getByText('What kind of interview would you like to run?')).toBeInTheDocument()
})

test('voice asked for on the start screen comes on once, reading the opening line', () => {
  openMockSetup(undefined, undefined, true)
  const { unmount } = render(<Page />)
  expect(screen.getByRole('button', { name: 'End voice' })).toBeInTheDocument()
  expect(voice.say).toHaveBeenCalledTimes(1)
  expect(voice.say.mock.calls[0][0]).toBe('What kind of interview would you like to run?')
  // Used up, so a reload doesn't open the mic without a click
  expect(window.history.state?.voice).toBeUndefined()
  unmount()
  render(<Page />)
  expect(screen.getByRole('button', { name: 'Start voice conversation' })).toBeInTheDocument()
})

test('with a first message, voice reads the reply to it, not the opening line', async () => {
  openMockSetup(undefined, 'a quick LBO round', true)
  render(<Page />)
  expect(screen.getByRole('button', { name: 'End voice' })).toBeInTheDocument()
  expect(voice.say).not.toHaveBeenCalled()
  await waitFor(() => expect(voice.say).toHaveBeenCalledTimes(1))
  expect(voice.say.mock.calls[0][0]).toMatch(/^I couldn’t follow that/)
  expect(window.history.state).toEqual({ message: 'a quick LBO round' })
})
