import { act, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import {
  currentProgress,
  recordSessionConcept,
  resetProgress,
  saveConversation,
} from '@/data/progress'
import { syllabusFor } from '@/data/syllabus'
import { questionByNumber } from '@/data/questions'
import { findLesson } from '@/data/sessions'
import { navigate } from '@/lib/router'
import { library, main, openQuestionBank, shownCount } from '@/test/app'

test('the study library: the topics first (All, where it opens, then each), an overview, then a topic’s Red Book sections', async () => {
  const user = userEvent.setup()
  // One session finished and one in progress, so every part of the overview has something in it
  for (const c of syllabusFor('acc-fs-1')) recordSessionConcept('acc-fs-1', c.id, 'understood')
  recordSessionConcept('acc-fs-4', syllabusFor('acc-fs-4')[0].id, 'understood')
  window.history.replaceState(null, '', '/sessions')
  render(<App />)
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Study sessions')
  // The heading says where you are, so the breadcrumb stops at Study
  expect(screen.getByRole('navigation', { name: 'Breadcrumb' })).toHaveTextContent(
    /^AI Coach\/Study(?!\/)/,
  )
  // The overview loads the mock data with it, which takes a while on the first render
  await screen.findByRole('region', { name: 'Finished' }, { timeout: 10_000 })
  // Status isn't a tab; it's a filter
  expect(screen.queryByRole('tab', { name: 'In progress' })).not.toBeInTheDocument()
  // The topics come first, above the overview and the topic's sections
  const tabs = screen.getByRole('tablist', { name: 'Topic' })
  expect(
    tabs.compareDocumentPosition(screen.getByRole('heading', { name: 'For you' })) &
      Node.DOCUMENT_POSITION_FOLLOWING,
  ).toBeTruthy()
  // It opens on All, every topic under its name; a topic's tab shows just that topic
  const all = within(tabs).getAllByRole('tab')[0]
  expect(all).toHaveTextContent(/^All\d+$/)
  expect(all).toHaveAttribute('aria-selected', 'true')
  expect(screen.getByRole('heading', { level: 2, name: 'Accounting' })).toBeInTheDocument()
  await user.click(within(tabs).getByRole('tab', { name: /^Accounting/ }))
  expect(screen.getAllByRole('heading', { level: 2 }).map((h) => h.textContent)).toEqual([
    'In progress',
    'For you',
    'Finished',
    'Financial Statements & Accrual Concepts',
    'Financial Statement Analysis',
    'Advanced Accounting',
  ])

  // Status is in the Filters menu, and shows as a chip when on
  await user.click(main().getByRole('button', { name: /^Filters/ }))
  expect(main().queryByRole('menuitemcheckbox', { name: 'Starred' })).not.toBeInTheDocument()
  await user.hover(main().getByRole('menuitem', { name: /^Status/ }))
  await user.click(
    within(main().getByRole('menu', { name: 'Status' })).getByRole('menuitemradio', {
      name: 'Done',
    }),
  )
  expect(window.location.search).toBe('?topic=accounting&status=complete')
  await user.click(main().getByRole('button', { name: 'Remove Done' }))
  expect(window.location.search).toBe('?topic=accounting')
}, 15_000)

// What the AI returns for a build (server/build.ts): four concepts, each with one question.
const builtReply = {
  scope: 'finance',
  title: 'Sale-Leaseback Accounting',
  intro: 'How a sale-leaseback moves through the three statements.',
  concepts: [1, 2, 3, 4].map((n) => ({
    title: `Leaseback concept ${n}`,
    goal: `Explain leaseback concept ${n} in your own words.`,
    question: {
      q: `How would you walk me through leaseback concept ${n}?`,
      a: `A clear answer about concept ${n}.`,
      keyPoints: ['First point', 'Second point', 'Third point'],
      difficulty: 'medium',
    },
  })),
}
// The build answers as given; the tutor's own turns find no AI, as in the other tests.
const answerBuild = (status: number, body: unknown, headers?: Record<string, string>) =>
  vi
    .spyOn(globalThis, 'fetch')
    .mockImplementation(async (_url, init) =>
      String(init?.body).includes('"kind":"build"')
        ? new Response(JSON.stringify(body), { status, headers })
        : new Response('{}', { status: 503 }),
    )
const buildDialog = async (user: ReturnType<typeof userEvent.setup>) => {
  await user.click(screen.getByRole('button', { name: 'Build your own session' }))
  return within(
    await screen.findByRole('dialog', { name: 'Build your own session' }, { timeout: 10_000 }),
  )
}

test('Build your own session: the AI’s session is saved with its questions, opens, and is listed under Your sessions', async () => {
  const user = userEvent.setup()
  resetProgress()
  const fetch = answerBuild(200, builtReply)
  library()
  render(<App />)
  expect(screen.queryByRole('heading', { name: 'Your sessions' })).not.toBeInTheDocument()
  const dialog = await buildDialog(user)
  await user.type(dialog.getByLabelText('What would you like a session on?'), 'sale leasebacks')
  await user.click(dialog.getByRole('button', { name: 'Build session' }))
  // It opens as a study session of its own, marked as the AI's, with its questions to practice
  await waitFor(() => expect(window.location.pathname).toMatch(/^\/sessions\/[\w-]+$/), {
    timeout: 10_000,
  })
  expect(await screen.findByText('Written by AI')).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /^Practice 4/ })).toBeInTheDocument()
  // Only the topic, the role and the student model were sent
  const sent = JSON.parse(
    String(fetch.mock.calls.find(([, i]) => String(i?.body).includes('"kind":"build"'))![1]!.body),
  )
  expect(Object.keys(sent).sort()).toEqual(['kind', 'learner', 'role', 'topic'])
  expect(sent.topic).toBe('sale leasebacks')
  // Saved as the student's own questions, the AI's, in a set that is the session
  const saved = currentProgress()
  const set = Object.values(saved.sets)[0]
  expect(set).toMatchObject({ name: 'Sale-Leaseback Accounting', by: 'ai' })
  expect(set.session!.concepts.map((c) => c.id)).toEqual(['own-c1', 'own-c2', 'own-c3', 'own-c4'])
  expect(set.items.map((id) => saved.mine[id])).toMatchObject(
    builtReply.concepts.map((c) => ({ q: c.question.q, by: 'ai' })),
  )

  // Back in the library it is listed, and the same topic reopens it without another build
  act(() => navigate('/sessions?topic=accounting'))
  const yours = within(await screen.findByRole('region', { name: 'Your sessions' }))
  expect(yours.getByRole('button', { name: 'Sale-Leaseback Accounting' })).toBeInTheDocument()
  const again = await buildDialog(user)
  await user.type(again.getByLabelText('What would you like a session on?'), 'Leasebacks, sale')
  expect(again.getByText('You already built this:')).toBeInTheDocument()
  await user.click(again.getByRole('button', { name: 'Cancel' }))

  // Deleting asks first, then takes the session and its questions
  await user.click(yours.getByRole('button', { name: 'Delete Sale-Leaseback Accounting' }))
  await user.click(
    within(screen.getByRole('dialog', { name: /^Delete/ })).getByRole('button', { name: 'Delete' }),
  )
  await waitFor(() =>
    expect(screen.queryByRole('heading', { name: 'Your sessions' })).not.toBeInTheDocument(),
  )
  expect(currentProgress().sets).toEqual({})
  expect(currentProgress().mine).toEqual({})
  expect(
    fetch.mock.calls.filter(([, i]) => String(i?.body).includes('"kind":"build"')),
  ).toHaveLength(1)
  resetProgress()
}, 30_000)

test('Build your own session saves nothing and says why when the AI fails, is busy, or the topic is off', async () => {
  const user = userEvent.setup()
  resetProgress()
  library()
  render(<App />)
  const dialog = await buildDialog(user)
  const topic = dialog.getByLabelText('What would you like a session on?')
  await user.type(topic, 'sale leasebacks')
  for (const [status, body, headers, message] of [
    [502, { error: 'ai_unavailable' }, undefined, /couldn’t build this session/],
    // A reply that breaks the session's rules is no session
    [
      200,
      { ...builtReply, concepts: builtReply.concepts.slice(0, 2) },
      undefined,
      /couldn’t build/,
    ],
    [429, { error: 'rate_limited' }, { 'Retry-After': '120' }, /Try again in 2 minutes/],
    [200, { scope: 'off_topic' }, undefined, /finance interview topics/],
  ] as const) {
    const fetch = answerBuild(status, body, headers)
    await user.click(dialog.getByRole('button', { name: 'Build session' }))
    expect(await dialog.findByRole('alert')).toHaveTextContent(message)
    // The topic stays in the box
    expect(topic).toHaveValue('sale leasebacks')
    fetch.mockRestore()
  }
  expect(currentProgress().sets).toEqual({})
  expect(currentProgress().mine).toEqual({})
  expect(window.location.pathname).toBe('/sessions')
}, 30_000)

test('each section shows its completion count and a card per session, from real progress', () => {
  resetProgress()
  // Every concept in one session understood makes it complete
  for (const c of syllabusFor('acc-fs-1')) recordSessionConcept('acc-fs-1', c.id, 'understood')
  library()
  render(<App />)
  const fs = screen.getByRole('region', { name: 'Financial Statements & Accrual Concepts' })
  // The count is a segment per session, green once complete (the words are for screen readers)
  expect(within(fs).getByText('1 of 5 complete')).toHaveClass('sr-only')
  expect(fs.querySelectorAll('.bg-progress')).toHaveLength(1)
  expect(within(fs).getAllByRole('button')).toHaveLength(5)
  // A card is its icon, title and status: no intro line (the intro is still searched)
  expect(within(fs).queryByText(findLesson('acc-fs-1')!.lesson.intro)).not.toBeInTheDocument()
  expect(within(fs).getAllByRole('img', { name: 'Complete' })).toHaveLength(1)
  resetProgress()
})

test('search filters cards within the chapter', async () => {
  const user = userEvent.setup()
  library()
  render(<App />)
  // A search box beside Filters, like the Question Bank's
  const search = main().getByRole('searchbox', { name: 'Search all sessions' })
  await user.type(search, 'deferred revenue')
  expect(main().getByText('Working Capital Line Items')).toBeInTheDocument()
  expect(screen.getAllByRole('heading', { level: 2 }).map((h) => h.textContent)).toEqual([
    'Financial Statements & Accrual Concepts',
  ])

  // Singular and plural match either way
  await user.clear(search)
  await user.type(search, 'DTL')
  expect(main().getByText('Taxes: DTLs, DTAs & NOLs')).toBeInTheDocument()

  await user.clear(search)
  await user.type(search, 'SPAC mergers')
  expect(screen.getByText(/No session covers “SPAC mergers” yet/)).toBeInTheDocument()

  // Escape clears the search
  await user.keyboard('{Escape}')
  expect(search).toHaveValue('')
  expect(screen.getByRole('heading', { level: 2, name: 'Advanced Accounting' })).toBeVisible()
})

test('chapter tabs switch the curriculum', async () => {
  const user = userEvent.setup()
  library()
  render(<App />)
  const tabs = within(screen.getByRole('tablist', { name: 'Topic' }))
  // The role picker sits at the top right of the page (one setting for the whole app)
  expect(main().getByRole('combobox', { name: 'Role' })).toHaveValue('Investment Banking')

  await user.click(tabs.getByRole('tab', { name: /^Valuation\d+$/ }))
  expect(screen.getByRole('heading', { name: 'Intrinsic Valuation' })).toBeInTheDocument()

  // A short tab name is read out in full
  await user.click(tabs.getByRole('tab', { name: /^Industry \/ Deal Judgment, \d+$/ }))
  expect(screen.getByRole('heading', { name: 'Deal Judgment' })).toBeInTheDocument()

  // Topics outside the Red Book
  await user.click(tabs.getByRole('tab', { name: /^Brainteasers\d+$/ }))
  expect(screen.getByRole('heading', { name: 'Mental Math' })).toBeInTheDocument()
})

test('a lesson card draws its icon once the icons’ file is here', async () => {
  library()
  render(<App />)
  const card = main()
    .getAllByRole('button', { name: /^Margins, EBITDA & Non-Recurring Items/ })
    .at(-1)!
  await waitFor(() => expect(card.querySelector('svg.icon-duotone')).toBeInTheDocument())
})

test('clicking a card opens its coaching session, and back returns to the page', async () => {
  const user = userEvent.setup()
  library()
  render(<App />)
  // The library's card (it can also be suggested under For you)
  await user.click(
    main()
      .getAllByRole('button', { name: /^Margins, EBITDA & Non-Recurring Items/ })
      .at(-1)!,
  )
  // AI Coach / the fixed mode / the session, and the composer shows the mode, not a chip. The
  // session's page is a file of its own, which may still be on its way at the click.
  expect(await screen.findByRole('navigation', { name: 'Breadcrumb' })).toHaveTextContent(
    /^AI Coach\/Study\/Margins, EBITDA & Non-Recurring Items/,
  )
  expect(screen.getByTitle('The mode is set for this conversation')).toHaveTextContent('Study')
  expect(screen.queryByRole('button', { name: /^Remove/ })).not.toBeInTheDocument()
  // The plain opener is the fallback once the tutor's request, which first builds the student
  // model, finds no AI
  expect(
    await screen.findByText(
      /Let's dive into Margins, EBITDA & Non-Recurring Items/,
      {},
      { timeout: 5000 },
    ),
  ).toBeInTheDocument()

  // Send is off until there's text; Enter sends, and with no AI here the tutor says so
  const input = screen.getByRole('textbox', { name: 'Your response' })
  expect(screen.getByRole('button', { name: 'Send' })).toBeDisabled()
  await user.type(input, 'It shows operating performance{Enter}')
  expect(screen.getByText('It shows operating performance')).toBeInTheDocument()
  expect(
    await screen.findByText(/can't reach the AI tutor/, {}, { timeout: 2000 }),
  ).toBeInTheDocument()

  // Back goes to the AI Coach start screen, on Sessions with Study picked
  await user.click(screen.getByRole('button', { name: 'Back to Study' }))
  expect(window.location.pathname).toBe('/coach')
  // Its file may still be on its way (the app asks for the other pages a second after it shows).
  expect(
    await screen.findByRole('heading', { level: 2, name: 'What do you want to learn?' }),
  ).toBeInTheDocument()
})

test('sidebar History: a session started now joins the top, opens, and New conversation starts fresh', async () => {
  const user = userEvent.setup()
  resetProgress()
  window.history.replaceState(null, '', '/coach')
  render(<App />)
  const sidebar = within(screen.getByRole('complementary'))
  const history = within(sidebar.getByRole('region', { name: 'History' }))
  const title = findLesson('acc-fs-4')!.lesson.title
  expect(history.queryByRole('button', { name: title })).toBeNull()

  // Started elsewhere, it shows up without a reload
  act(() => recordSessionConcept('acc-fs-4', syllabusFor('acc-fs-4')[0].id, 'shaky'))
  const row = history.getByRole('button', { name: title })
  await user.click(row)
  expect(window.location.pathname).toBe('/sessions/acc-fs-4')
  expect(row).toHaveAttribute('aria-current', 'true')

  // New conversation: the AI Coach start on its last tab, ready to type
  await user.click(sidebar.getByRole('button', { name: 'New conversation' }))
  expect(window.location.pathname).toBe('/coach')
  const field = await screen.findByRole('textbox', { name: / message$/ })
  await waitFor(() => expect(field).toHaveFocus())
  // From the start screen itself, it clears what was typed there
  await user.type(field, 'terminal value')
  await user.click(sidebar.getByRole('button', { name: 'New conversation' }))
  await waitFor(() => expect(screen.getByRole('textbox', { name: / message$/ })).toHaveValue(''))
  expect(row).not.toHaveAttribute('aria-current')
  resetProgress()
})

test('a question reopened from the sidebar goes back to its list, not the page you were just on', async () => {
  const user = userEvent.setup()
  render(<App />)
  const nav = within(screen.getByRole('navigation', { name: 'Main' }))
  await openQuestionBank(user)
  await user.click(screen.getByRole('button', { name: 'Open question ACC-1' }))
  expect(window.location.pathname).toBe('/questions/ACC-1')

  // Away to Mock Interviews, then back: the sidebar reopens the question
  await user.click(nav.getByRole('button', { name: 'AI Coach' }))
  await screen.findByRole('heading', { level: 1, name: 'AI Coach' })
  await user.click(nav.getByRole('button', { name: 'Questions' }))
  await waitFor(() => expect(window.location.pathname).toBe('/questions/ACC-1'))

  // The back link goes to the Question Bank list
  await user.click(screen.getByRole('button', { name: 'Back to Questions' }))
  await waitFor(() => expect(window.location.pathname).toBe('/questions'))
  expect(screen.getByRole('heading', { level: 1, name: 'Questions' })).toBeInTheDocument()
}, 15_000)

test('opens on Progress; main nav switches between Question Bank, AI Coach and Progress', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/')
  render(<App />)
  const nav = within(screen.getByRole('navigation', { name: 'Main' }))
  expect(await screen.findByRole('heading', { level: 1, name: /^Welcome/ })).toBeInTheDocument()
  expect(nav.getByRole('button', { name: 'Home' })).toHaveAttribute('aria-current', 'page')

  await user.click(nav.getByRole('button', { name: 'Questions' }))
  expect(await screen.findByRole('heading', { level: 1, name: 'Questions' })).toBeInTheDocument()

  await user.click(nav.getByRole('button', { name: 'AI Coach' }))
  expect(await screen.findByRole('heading', { level: 1, name: 'AI Coach' })).toBeInTheDocument()

  await user.click(nav.getByRole('button', { name: 'Home' }))
  expect(await screen.findByRole('heading', { level: 1, name: /^Welcome/ })).toBeInTheDocument()

  await user.click(nav.getByRole('button', { name: 'AI Coach' }))
  expect(window.location.pathname).toBe('/coach')
  expect(screen.getByRole('tablist', { name: 'AI Coach' })).toBeInTheDocument()
})

test('sidebar collapses to an icon rail that still navigates, and expands again', async () => {
  const user = userEvent.setup()
  render(<App />)
  await user.click(screen.getByRole('button', { name: 'Collapse sidebar' }))
  const rail = within(screen.getByRole('navigation', { name: 'Main' }))
  // Its label stays in the item (shown as a tooltip on hover and focus)
  expect(rail.getByRole('button', { name: 'Questions' })).toHaveTextContent('Questions')
  expect(screen.queryByRole('button', { name: /profile and settings$/ })).toBeNull()
  await user.click(rail.getByRole('button', { name: 'Questions' }))
  expect(rail.getByRole('button', { name: 'Questions' })).toHaveAttribute('aria-current', 'page')
  await user.click(screen.getByRole('button', { name: 'Expand sidebar' }))
  expect(screen.getByRole('button', { name: /profile and settings$/ })).toBeInTheDocument()
})

test('the profile shows the role, switches it, and holds the theme switch', async () => {
  const user = userEvent.setup()
  render(<App />)
  const sidebar = within(screen.getByRole('complementary'))
  // No accounts in the prototype, so nothing implies one.
  expect(sidebar.queryByRole('button', { name: 'Log out' })).not.toBeInTheDocument()
  const profile = sidebar.getByRole('button', {
    name: 'Your profile, Investment Banking: profile and settings',
  })
  await user.click(profile)
  const card = within(screen.getByRole('dialog', { name: 'Profile and settings' }))
  expect(card.getByRole('radio', { name: 'Investment Banking' })).toHaveFocus()
  // With no name typed, no placeholder person or school stands in for the student.
  expect(screen.queryByText(/John Doe|Wall Street Prep University/)).not.toBeInTheDocument()
  await user.click(card.getByRole('radio', { name: 'Private Equity' }))
  expect(profile).toHaveAccessibleName('Your profile, Private Equity: profile and settings')
  expect(card.getByText('Preparing for Private Equity')).toBeInTheDocument()
  await user.click(card.getByRole('radio', { name: 'Investment Banking' }))
  // The prep is always the role's always- and often-asked questions: no depth to choose
  expect(card.queryByRole('radio', { name: /^(Focused|Comprehensive)/ })).not.toBeInTheDocument()
  const toggle = card.getByRole('switch', { name: 'Dark theme' })
  expect(toggle).toHaveAttribute('aria-checked', 'false')
  await user.click(toggle)
  expect(toggle).toHaveAttribute('aria-checked', 'true')
  expect(document.documentElement).toHaveClass('dark')
  await user.click(toggle)
  expect(document.documentElement).not.toHaveClass('dark')
})

test('Home: the level for the role, the path, topic grades, and a weak concept to learn or test', async () => {
  const user = userEvent.setup()
  // Two drills that missed the same concept
  const { recordDrill } = await import('@/data/progress')
  recordDrill(questionByNumber('ACC-5')!.id, {
    verdict: 'almost',
    points: ['hit', 'hit', 'missed'],
  })
  recordDrill(questionByNumber('ACC-6')!.id, {
    verdict: 'almost',
    points: questionByNumber('ACC-6')!
      .keyPoints!.filter((p) => !/^Watch out/.test(p))
      .map(() => 'missed'),
  })
  // Old Focus Areas links land on Home, at its own address
  window.history.replaceState(null, '', '/focus-areas')
  render(<App />)
  await waitFor(() => expect(window.location.pathname).toBe('/home'))
  // A level, not a number, and how many more questions the next one takes (said to screen readers
  // only): a quarter of the 58 always- and 130 often-asked questions, less ACC-5 and ACC-6 (always
  // asked for Investment Banking)
  const stand = within(
    await screen.findByRole('region', { name: 'Your level: Intern, 45 questions to Analyst' }),
  )
  expect(stand.getByText('Intern')).toBeInTheDocument()
  expect(stand.queryByText(/to Analyst/)).not.toBeInTheDocument()
  // The recommended next step names the stage you're on
  const next = screen.getByRole('region', { name: 'Your next step' })
  expect(
    within(next).getByRole('button', {
      name: /^Start mock interview: Your Story, \d+ of \d+ done$/,
    }),
  ).toBeInTheDocument()
  const topics = within(screen.getByRole('region', { name: 'By topic' }))
  const row = (topic: string) =>
    topics.getByRole('button', { name: topic }).closest('li') as HTMLElement
  // No old Core / Light labels; each topic says where it stands and what to do next
  expect(row('Accounting')).not.toHaveTextContent(/Core/)
  expect(row('Accounting')).toHaveTextContent(
    /Intern.*2 of 38 practiced.*\d+ of \d+ concepts understood.*Practice$/,
  )
  expect(row('Accounting')).toHaveTextContent(/\d+% to goal/)
  // What's drawn (the level's practiced count, the bar's percentage, "understood") is for screen
  // readers; the row shows the level, the concepts, the average's band with its mark and the action
  const visible = (el: Element) => {
    const copy = el.cloneNode(true) as Element
    copy.querySelectorAll('.sr-only').forEach((n) => n.remove())
    return copy.textContent
  }
  expect(visible(row('Accounting'))).toMatch(/^AccountingIntern\d+ of \d+ concepts.*Practice$/)
  expect(visible(row('Accounting'))).not.toMatch(/practiced|to goal|understood/)
  // How many concepts are understood says what it counts, on hover and on focus
  const concepts = within(row('Accounting')).getByText(/of \d+ concepts$/)
  expect(concepts).toHaveAttribute('tabindex', '0')
  expect(concepts).toHaveAccessibleDescription(
    'Ideas behind these questions you’ve shown you understand, in a study session or your drills',
  )
  // An untouched graded topic has no level, average or bar yet: empty cells with no dash, dropped
  // from the stacked phone row
  expect(row('Valuation').querySelectorAll('[data-empty]')).toHaveLength(3)
  expect(row('Valuation')).not.toHaveTextContent('—')
  // A topic with nothing practiced yet is its name and its action alone (no dashes, no "Not
  // tested", no "0% to goal"), what's missing said to screen readers
  expect(row('Brainteasers')).toHaveTextContent(/Not tested.*0 of 2 practiced.*Practice$/)
  expect(row('Brainteasers')).not.toHaveTextContent(/to goal/)
  expect(visible(row('Brainteasers'))).toBe('BrainteasersPractice')
  expect(row('Brainteasers').querySelector('.report-topic')).toHaveAttribute('data-untested')
  // "Not tested yet" is folded into the table
  expect(screen.queryByRole('region', { name: 'Not tested yet' })).not.toBeInTheDocument()

  // The action opens the Question Bank filtered to just those questions, not the Coach
  await user.click(within(row('Accounting')).getByRole('button', { name: /^Practice: Accounting/ }))
  await waitFor(() => expect(window.location.pathname).toBe('/questions'))
  expect(window.location.search).toBe('?topic=accounting&tier=always%2Cusually&score=none')
  expect(screen.queryByRole('region', { name: 'Drill' })).not.toBeInTheDocument()
  // Accounting's 38 always- and often-asked questions, less the two drilled
  await screen.findByText('1–36 of 36')
  expect(shownCount()).toBe(36)
  await user.click(
    within(screen.getByRole('navigation', { name: 'Main' })).getByRole('button', {
      name: 'Home',
    }),
  )
  expect(
    await screen.findByRole('region', { name: 'By topic' }, { timeout: 3000 }),
  ).toBeInTheDocument()

  // The role changes the list, and is remembered; Home has no picker, the profile menu has it
  await user.click(
    within(screen.getByRole('complementary')).getByRole('button', {
      name: /^Your profile, .*: profile and settings$/,
    }),
  )
  await user.click(
    within(screen.getByRole('dialog', { name: 'Profile and settings' })).getByRole('radio', {
      name: 'Sales & Trading',
    }),
  )
  expect(
    within(screen.getByRole('region', { name: 'By topic' }))
      .getByRole('button', { name: 'Brainteasers' })
      .closest('li'),
  ).toHaveTextContent('0 of 24 practiced')
  expect(localStorage.getItem('role')).toBe('Sales & Trading')

  // No "next 3 things" for now
  expect(screen.queryByRole('region', { name: 'Next steps' })).not.toBeInTheDocument()
})

test('leaving a section from the sidebar and coming back returns to where you were', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions/ACC-2')
  render(<App />)
  const heading = await screen.findByRole('heading', { level: 1 })
  const question = heading.textContent
  const sidebar = within(screen.getByRole('complementary'))

  await user.click(sidebar.getByRole('button', { name: 'AI Coach' }))
  expect(window.location.pathname).toBe('/coach')
  await user.click(sidebar.getByRole('button', { name: 'Questions' }))
  expect(window.location.pathname).toBe('/questions/ACC-2')
  expect(await screen.findByRole('heading', { level: 1 })).toHaveTextContent(question!)

  // Clicking the section you're in goes to its top level
  await user.click(sidebar.getByRole('button', { name: 'Questions' }))
  expect(window.location.pathname).toBe('/questions')
})

test('search finds a past study conversation by what was said, and opens it there', async () => {
  const user = userEvent.setup()
  resetProgress()
  saveConversation({
    id: 'c1',
    lessonId: 'acc-fs-3',
    startedAt: 1,
    origin: { kind: 'drill', number: 'ACC-40' },
    messages: [
      { from: 'coach', text: 'Okay, let’s do a guided study session on this next.' },
      { from: 'student', text: 'Why is goodwill tested for impairment?' },
    ],
    current: null,
    covered: [],
  })
  render(<App />)

  // ⌘K (or the sidebar's Search) opens it
  await user.keyboard('{Meta>}k{/Meta}')
  const dialog = within(screen.getByRole('dialog', { name: 'Search your study history' }))
  await user.type(dialog.getByRole('combobox', { name: 'Search' }), 'impairment')
  // One row per matching conversation: the session's title, with the matched words under it
  const row = dialog.getByRole('option', { name: /Depreciation, Capex & Intangibles/ })
  expect(within(row).getByText('impairment')).toBeInTheDocument()

  await user.click(row)
  expect(
    screen.queryByRole('dialog', { name: 'Search your study history' }),
  ).not.toBeInTheDocument()
  expect(window.location.pathname).toBe('/sessions/acc-fs-3')
  expect(window.location.search).toBe('?c=c1&m=1')
  expect(await screen.findByText('Why is goodwill tested for impairment?')).toBeInTheDocument()
})
