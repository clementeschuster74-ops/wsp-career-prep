import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import {
  mockTitle,
  recordDrill,
  resetProgress,
  saveMock,
  toggleStar,
  type MockInterview,
} from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { setupLine, type MockSetup } from '@/data/mock'
import { openMockSetup } from '@/lib/coachMode'
import { setRole, useRole } from '@/lib/role'
import { MockHome } from './MockHome'
import { MockInterviews } from './MockInterviews'

beforeEach(() => {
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

test('the start content: recommendations from your record, and the role’s interviews', async () => {
  const user = userEvent.setup()
  toggleStar(questionByNumber('ACC-5')!.id)
  render(<MockHome />)
  // Nothing finished or in progress yet
  expect(screen.queryByRole('region', { name: 'Last interview' })).not.toBeInTheDocument()
  expect(screen.queryByRole('region', { name: 'Continue' })).not.toBeInTheDocument()

  // Nothing drilled yet: starred, and the must-know questions not tried
  const forYou = within(screen.getByRole('region', { name: 'A good place to start' }))
  expect(forYou.getByRole('button', { name: /^Your starred questions/ })).toBeInTheDocument()
  expect(
    forYou.getByRole('button', { name: /^Always-asked questions you haven’t tried/ }),
  ).toBeInTheDocument()
  expect(
    forYou.queryByRole('button', { name: /^Strengthen your weak areas/ }),
  ).not.toBeInTheDocument()

  // Two suggestions, and the way to all of them
  expect(forYou.getAllByRole('button')).toHaveLength(3)
  expect(forYou.getByRole('button', { name: 'Browse all interviews' })).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: /^Technical screen/ })).not.toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'Browse all interviews' }))
  const suggested = within(screen.getByRole('region', { name: 'All interviews' }))
  expect(suggested.getByRole('button', { name: /^First round/ })).toHaveTextContent(
    '25–30 min · Adaptive',
  )
  expect(suggested.getByRole('button', { name: /^LBO fundamentals/ })).toBeInTheDocument()
  await user.type(screen.getByRole('searchbox', { name: 'Find an interview' }), 'no-such-format')
  expect(screen.getByRole('status')).toHaveTextContent('No interviews match')
  await user.clear(screen.getByRole('searchbox', { name: 'Find an interview' }))
  await user.type(screen.getByRole('searchbox', { name: 'Find an interview' }), 'LBO fundamentals')
  expect(suggested.getByRole('button', { name: /^LBO fundamentals/ })).toBeVisible()
  expect(suggested.queryByRole('button', { name: /^First round/ })).not.toBeInTheDocument()
})

test('switching the role changes the catalog', async () => {
  const user = userEvent.setup()
  setRole('Private Equity')
  render(<MockHome />)
  await user.click(screen.getByRole('button', { name: 'Browse all interviews' }))
  const suggested = within(screen.getByRole('region', { name: 'All interviews' }))
  expect(suggested.getByRole('button', { name: /^LBO technical/ })).toBeInTheDocument()
  expect(suggested.getByRole('button', { name: /^Deal walkthrough/ })).toBeInTheDocument()
  expect(suggested.queryByRole('button', { name: /^Technical screen/ })).not.toBeInTheDocument()
})

test('weak areas: low scores bring a weak-areas interview and a tune-up on the weakest topics', () => {
  for (const n of ['ACC-1', 'ACC-2'])
    recordDrill(questionByNumber(n)!.id, {
      verdict: 'needs-work',
      points: ['missed', 'missed', 'partial'],
    })
  render(<MockHome />)
  const forYou = within(screen.getByRole('region', { name: 'A good place to start' }))
  expect(forYou.getByRole('button', { name: /^Strengthen your weak areas/ })).toBeInTheDocument()
  expect(forYou.getByRole('button', { name: /^Accounting tune-up/ })).toBeInTheDocument()
  expect(
    forYou.queryByRole('button', { name: /^Always-asked questions you haven’t tried/ }),
  ).not.toBeInTheDocument()
})

test('a custom interview: one question at a time in a card, each answer kept in the thread', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/mock-interviews/new')
  const { rerender } = render(<Page />)

  // The role comes from the app's setting, so the first question is what to practice. One
  // coordinator line, no message the student didn't send, and the question only in its card.
  expect(
    thread().getByText('Let’s set up your Investment Banking mock interview.'),
  ).toBeInTheDocument()
  expect(thread().queryByText('Let’s set up a mock interview')).not.toBeInTheDocument()
  expect(card().getByText('What kind of interview would you like to run?')).toBeInTheDocument()
  expect(screen.getAllByText('What kind of interview would you like to run?')).toHaveLength(1)
  expect(screen.getByRole('textbox', { name: 'Message the coordinator' })).toHaveAttribute(
    'placeholder',
    'Tell the coordinator what you want',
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
  await user.click(card().getByRole('button', { name: 'Skip' }))
  expect(thread().getByText('Skipped: Adaptive')).toBeInTheDocument()

  expect(card().getByText('Ready to begin?')).toBeInTheDocument()
  expect(
    thread().getByText(
      /a technical-heavy Investment Banking interview on LBO \/ Sponsors, about 15 questions, adaptive difficulty\. I’ll hold all feedback until the end/,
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

test('keyboard: number keys pick an option', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/mock-interviews/new')
  render(<Page />)
  await user.keyboard('2')
  expect(thread().getByText('Technical-heavy, got it.')).toBeInTheDocument()
  expect(card().getByText('How challenging should I make it?')).toBeInTheDocument()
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
  await user.click(card().getByRole('button', { name: 'Something else' }))
  await user.type(screen.getByRole('textbox', { name: 'Something else' }), 'quant trading{Enter}')
  expect(await thread().findByText(/I couldn’t follow that/)).toBeInTheDocument()
  expect(card().getByText('What kind of interview would you like to run?')).toBeInTheDocument()
})

test('a suggested interview skips to the confirmation, with a way out', async () => {
  const user = userEvent.setup()
  const { rerender } = render(
    <>
      <MockHome />
      <Page />
    </>,
  )
  await user.click(screen.getByRole('button', { name: 'Browse all interviews' }))
  const grid = within(screen.getByRole('region', { name: 'All interviews' }))
  await user.click(grid.getByRole('button', { name: /^Technical screen/ }))
  rerender(<Page />)
  expect(thread().getByText('Give me a technical screen mock interview.')).toBeInTheDocument()
  expect(
    thread().getByText(
      /^You picked Technical screen\. A concentrated technical interview .* It’s about 8 questions \(20 min\) at standard difficulty\./,
    ),
  ).toBeInTheDocument()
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

test('the start content picks up the interview in progress and shows the last one finished', () => {
  const base = { role: 'Investment Banking', target: 'medium', rounds: [] }
  const setup = { mix: 'technical', topics: [], length: 'quick' } as unknown as MockSetup
  saveMock({
    ...base,
    id: 'old',
    startedAt: 1,
    done: true,
    setup,
    rounds: [{ turns: [], answers: [{ score: 8 }, { score: 7 }] }],
  } as unknown as MockInterview)
  saveMock({ ...base, id: 'now', startedAt: 2, done: false, setup } as unknown as MockInterview)
  render(<MockHome />)
  expect(
    within(screen.getByRole('region', { name: 'Continue' })).getByRole('button', {
      name: /^Technical · Quick round\s*In progress · Today/,
    }),
  ).toBeInTheDocument()
  expect(
    within(screen.getByRole('region', { name: 'Last interview' })).getByRole('button', {
      name: /7\.5\/10 average · Today · see feedback/,
    }),
  ).toBeInTheDocument()
})
