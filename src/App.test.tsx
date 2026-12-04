import { act, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from './App'
import {
  lastScore,
  recordDrill,
  recordSessionConcept,
  resetProgress,
  saveConversation,
} from '@/data/progress'
import { syllabusFor } from '@/data/syllabus'
import { questionByNumber } from '@/data/questions'
import { chaptersFor, type Chapter } from '@/data/curriculum'
import { TOPIC_QUESTIONS } from '@/data/questionIndex'
import { askTierOf } from '@/data/relevance'
import { findLesson } from '@/data/sessions'

const main = () => within(screen.getByRole('main'))

// The library, a topic at a time (Study Sessions opens on For you).
const library = (path = '/sessions?topic=accounting') => window.history.replaceState(null, '', path)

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

// Opens Questions, which opens on All questions, on Accounting.
const openQuestionBank = async (user: ReturnType<typeof userEvent.setup>) => {
  await user.click(screen.getByRole('button', { name: 'Questions' }))
  // The list is the page's first render, so the first look allows for its lazy chunk loading
  return screen.findByRole(
    'button',
    { name: /^ACC-1\s*Walk me through the three financial statements/ },
    { timeout: 10_000 },
  )
}
// Presses one of a filter's buttons (in its set on the list page).
// The list's Filters menu: opens it (if it isn't), then a facet's options beside it.
type User = ReturnType<typeof userEvent.setup>
const openFilters = async (user: User) => {
  if (!main().queryByRole('menu', { name: 'Filters' }))
    await user.click(main().getByRole('button', { name: /^Filters/ }))
}
const filterOption = async (user: User, facet: string, option: string) => {
  await openFilters(user)
  await user.hover(main().getByRole('menuitem', { name: new RegExp(`^${facet}`) }))
  // Filters take several options; Sort takes one
  return within(main().getByRole('menu', { name: facet })).getByRole(
    facet === 'Sort' ? 'menuitemradio' : 'menuitemcheckbox',
    { name: option },
  )
}
const pick = async (user: User, facet: string, option: string) =>
  user.click(await filterOption(user, facet, option))
// Starred sits with the tags beside the search, not in the Filters menu.
const starredToggle = () =>
  within(main().getByRole('group', { name: 'Your tags' })).getByRole('button', {
    name: 'Starred',
  })
// A row's meta glyphs are icons; their words are hidden text (and a tooltip, which isn't read).
const srOnly = { selector: '.sr-only' }
// The toggle under the list for questions outside the role (an eye and how many).
const outside = () => main().getByRole('button', { name: /outside your role|more match/ })
// How many questions the list shows: All questions' pager total, or your list's rows.
const shownCount = () => {
  const total = main().queryByText(/^[\d,]+–[\d,]+ of [\d,]+$/)?.textContent
  return total
    ? Number(total.split(' of ')[1].replace(',', ''))
    : main().getAllByRole('button', { name: /^[A-Z]+-\d+/ }).length
}

// A heavy full render: 15s, since it passes in ~2s alone but overruns 5s when the whole suite shares the CPU
test('question bank filters by difficulty and score', async () => {
  const user = userEvent.setup()
  render(<App />)
  const first = await openQuestionBank(user)
  // How often it's asked for the role, then how hard it is, sit under the question as icons
  expect(within(first.closest('li')!).getByText('Always asked', srOnly)).toBeInTheDocument()
  expect(within(first.closest('li')!).getByText('Easy', srOnly)).toBeInTheDocument()
  // Each question has a permanent number
  expect(within(first).getByText('ACC-1')).toBeInTheDocument()

  // Each filter is in the Filters menu, its options beside it
  const all = shownCount()
  await pick(user, 'Difficulty', 'Hard')
  expect(await filterOption(user, 'Difficulty', 'Hard')).toHaveAttribute('aria-checked', 'true')
  // and what's on shows beside the button, as its icon, with a dot on the button
  expect(main().getByRole('button', { name: 'Remove Hard' })).toBeInTheDocument()
  expect(main().getByRole('button', { name: 'Filters, 1 on' })).toBeInTheDocument()
  const hard = shownCount()
  expect(hard).toBeGreaterThan(0)
  expect(hard).toBeLessThan(all)
  // Options in a filter add up: Medium too shows Hard or Medium; turning one off leaves the other
  await pick(user, 'Difficulty', 'Medium')
  expect(await filterOption(user, 'Difficulty', 'Medium')).toHaveAttribute('aria-checked', 'true')
  expect(await filterOption(user, 'Difficulty', 'Hard')).toHaveAttribute('aria-checked', 'true')
  expect(new URLSearchParams(window.location.search).get('difficulty')?.split(',').sort()).toEqual([
    'hard',
    'medium',
  ])
  expect(shownCount()).toBeGreaterThan(hard)
  await pick(user, 'Difficulty', 'Hard')
  expect(await filterOption(user, 'Difficulty', 'Hard')).toHaveAttribute('aria-checked', 'false')
  expect(window.location.search).toContain('difficulty=medium')
  await pick(user, 'Difficulty', 'Medium')
  expect(shownCount()).toBe(all)
  await pick(user, 'Difficulty', 'Hard')
  await pick(user, 'Score', 'Not Drilled')
  expect(shownCount()).toBeLessThanOrEqual(hard)
  // Clear filters resets every facet
  await openFilters(user)
  await user.click(main().getByRole('menuitem', { name: 'Clear filters' }))
  expect(shownCount()).toBe(all)
  expect(main().queryByRole('button', { name: /^Remove/ })).not.toBeInTheDocument()

  // Sort is in the menu too: by number by default; another shows as a chip, and goes in the URL
  const numbers = () =>
    main()
      .getAllByRole('button', { name: /^ACC-\d+/ })
      .map((b) => b.textContent!.match(/^ACC-\d+/)![0])
  expect(numbers()[0]).toBe('ACC-1')
  await pick(user, 'Sort', 'Difficulty: hardest first')
  expect(window.location.search).toContain('sort=difficulty-desc')
  expect(
    main()
      .getAllByRole('button', { name: /^ACC-\d+/ })[0]
      .closest('li'),
  ).toHaveTextContent('Hard')
  await user.click(main().getByRole('button', { name: 'Remove Difficulty: hardest first' }))
  expect(numbers()[0]).toBe('ACC-1')
}, 15_000)

test('students star questions and filter to their starred ones', async () => {
  resetProgress()
  const user = userEvent.setup()
  render(<App />)
  await openQuestionBank(user)
  const all = shownCount()
  await user.click(starredToggle())
  expect(screen.getByText(/No starred questions yet/)).toBeInTheDocument()
  await user.click(starredToggle())
  await user.click(screen.getAllByRole('button', { name: 'Star question' })[0])
  await user.click(starredToggle())
  expect(shownCount()).toBe(1)
  expect(screen.getByRole('button', { name: 'Unstar question' })).toBeInTheDocument()

  // With a star saved, an empty view blames the other filters and offers to clear them
  await pick(user, 'Difficulty', 'Hard')
  expect(screen.queryByText(/No starred questions yet/)).not.toBeInTheDocument()
  expect(screen.getByText('No matching questions')).toBeInTheDocument()
  await user.click(main().getByRole('button', { name: 'Clear filters' }))
  expect(starredToggle()).toHaveAttribute('aria-pressed', 'false')
  expect(shownCount()).toBe(all)
}, 15_000)

test('question bank shows 50 questions a page, with a choice of page size', async () => {
  const user = userEvent.setup()
  render(<App />)
  await openQuestionBank(user)
  // Accounting asks fewer than 50 for the role; with the questions outside it, it runs to pages
  await user.click(outside())
  const rows = () => main().getAllByRole('button', { name: /^(Star|Unstar) question$/ }).length
  const pages = within(screen.getByRole('navigation', { name: 'Pages' }))
  const total = shownCount()
  expect(total).toBe(TOPIC_QUESTIONS.Accounting.length)
  expect(rows()).toBe(50)
  expect(pages.getByText(`1–50 of ${total}`)).toBeInTheDocument()

  await user.click(pages.getByRole('button', { name: 'Next page' }))
  expect(pages.getByRole('button', { name: 'Page 2' })).toHaveAttribute('aria-current', 'page')
  expect(pages.getByText(`51–100 of ${total}`)).toBeInTheDocument()

  // A bigger page size shows the whole topic and hides the page buttons
  await user.selectOptions(pages.getByRole('combobox', { name: 'Questions per page' }), '250')
  expect(rows()).toBe(total)
  expect(pages.queryByRole('button', { name: 'Next page' })).not.toBeInTheDocument()
  await user.selectOptions(pages.getByRole('combobox', { name: 'Questions per page' }), '50')
  await user.click(outside())
}, 30_000)

test('a row shows its answer inline, while the star and the arrow stay independent', async () => {
  resetProgress()
  const user = userEvent.setup()
  render(<App />)
  const row = await openQuestionBank(user)
  const listItem = within(row.closest('li')!)
  const originalUrl = window.location.pathname + window.location.search
  expect(row).toHaveAttribute('aria-expanded', 'false')
  const answer = document.getElementById(row.getAttribute('aria-controls')!)!
  expect(answer).toHaveAttribute('inert')

  // The row shows the answer in place
  await user.click(row)
  expect(window.location.pathname + window.location.search).toBe(originalUrl)
  expect(row).toHaveAttribute('aria-expanded', 'true')
  expect(answer).toHaveTextContent(/income statement/i)
  expect(answer).not.toHaveAttribute('inert')
  expect(listItem.getByRole('region')).toBeVisible()
  await user.click(listItem.getByRole('button', { name: 'Star question' }))
  expect(listItem.getByRole('button', { name: 'Unstar question' })).toHaveAttribute(
    'aria-pressed',
    'true',
  )
  expect(row).toHaveAttribute('aria-expanded', 'true')
  expect(window.location.pathname + window.location.search).toBe(originalUrl)

  // Escape closes it and returns to the row; the keyboard reopens it
  await user.keyboard('{Escape}')
  expect(row).toHaveAttribute('aria-expanded', 'false')
  expect(answer).toHaveAttribute('inert')
  expect(listItem.queryByRole('region')).not.toBeInTheDocument()
  expect(row).toHaveFocus()
  await user.keyboard('{Enter}')
  expect(row).toHaveAttribute('aria-expanded', 'true')
  await user.keyboard(' ')
  expect(row).toHaveAttribute('aria-expanded', 'false')

  // One answer open at a time
  const secondRow = screen.getByRole('button', { name: /^ACC-2\D/ })
  await user.click(row)
  await user.click(secondRow)
  expect(row).toHaveAttribute('aria-expanded', 'false')
  expect(secondRow).toHaveAttribute('aria-expanded', 'true')
  await user.click(row)
  expect(secondRow).toHaveAttribute('aria-expanded', 'false')
  expect(window.location.pathname + window.location.search).toBe(originalUrl)

  // The arrow opens the question; Back keeps the open answer
  await user.click(listItem.getByRole('button', { name: 'Open question ACC-1' }))
  expect(window.location.pathname).toBe('/questions/ACC-1')
  await user.click(screen.getByRole('button', { name: 'Back to Questions' }))
  const restoredRow = await screen.findByRole('button', { name: /^ACC-1\D/ })
  expect(restoredRow).toHaveAttribute('aria-expanded', 'true')
  await user.click(restoredRow)
  expect(restoredRow).toHaveAttribute('aria-expanded', 'false')
}, 30_000)

test('the question reveals an inline answer; the arrow opens the question page', async () => {
  resetProgress()
  const user = userEvent.setup()
  render(<App />)
  const row = await openQuestionBank(user)

  // The question shows the inline answer, and clicking again hides it.
  await user.click(row)
  const inlineAnswer = document.getElementById(row.getAttribute('aria-controls')!)!
  expect(inlineAnswer).toHaveTextContent(/income statement/i)
  expect(inlineAnswer).toHaveAttribute('aria-hidden', 'false')
  await user.click(row)
  expect(inlineAnswer).toHaveAttribute('aria-hidden', 'true')

  // Only the arrow opens the question page, where the answer starts hidden.
  await user.click(screen.getByRole('button', { name: 'Open question ACC-1' }))
  const crumb = within(screen.getByRole('navigation', { name: 'Breadcrumb' }))
  expect(
    screen.getByRole('heading', {
      level: 1,
      name: /^Walk me through the three financial statements/,
    }),
  ).toBeInTheDocument()
  expect(crumb.getByText('ACC-1')).toBeInTheDocument()
  const h1 = () => screen.getByRole('heading', { level: 1 }).textContent
  const showAnswer = screen.getByRole('button', { name: 'Reveal answer' })
  expect(document.getElementById(showAnswer.getAttribute('aria-controls')!)).toHaveAttribute(
    'aria-hidden',
    'true',
  )
  await user.click(showAnswer)
  expect(document.getElementById(showAnswer.getAttribute('aria-controls')!)).toHaveAttribute(
    'aria-hidden',
    'false',
  )

  // Next hides the answer again; arrow keys step too
  const first1 = h1()
  await user.click(screen.getByRole('button', { name: /^Next question:/ }))
  const second = h1()
  expect(second).not.toBe(first1)
  expect(screen.getByRole('button', { name: 'Reveal answer' })).toBeInTheDocument()
  await user.keyboard('{ArrowRight}')
  expect(h1()).not.toBe(second)
  await user.keyboard('{ArrowLeft}')
  expect(h1()).toBe(second)

  // Contents jumps anywhere in the list
  await user.click(screen.getByRole('button', { name: 'Contents' }))
  const contents = within(screen.getByRole('dialog', { name: 'Contents' }))
  await user.click(contents.getByRole('button', { name: /^ACC-10\D/ }))
  expect(crumb.getByText('ACC-10')).toBeInTheDocument()
  expect(screen.queryByRole('dialog', { name: 'Contents' })).not.toBeInTheDocument()

  // Contents can narrow to starred questions
  await user.click(screen.getByRole('button', { name: 'Star question' }))
  await user.click(screen.getByRole('button', { name: 'Contents' }))
  const panel = within(screen.getByRole('dialog', { name: 'Contents' }))
  await user.click(panel.getByRole('button', { name: 'Starred' }))
  expect(panel.getAllByRole('button', { name: /^[A-Z]+-\d+/ })).toHaveLength(1)
  await user.click(panel.getByRole('button', { name: 'Starred' }))

  // Contents can switch topic; picking a question there browses that topic
  await user.selectOptions(panel.getByRole('combobox', { name: 'Topic' }), 'Valuation')
  await user.click(panel.getAllByRole('button', { name: /^VAL-1\D/ })[0])
  const crumbs = within(screen.getByRole('navigation', { name: 'Breadcrumb' }))
  expect(crumbs.getByText('VAL-1')).toBeInTheDocument()
  expect(crumbs.getByText('Valuation')).toBeInTheDocument()

  await user.click(screen.getByRole('button', { name: 'Back to Questions' }))
  expect(await screen.findByRole('heading', { level: 1, name: 'Questions' })).toBeInTheDocument()
}, 15_000)

test('a question opened from a filtered list says so, and can widen to the whole topic', async () => {
  const user = userEvent.setup()
  render(<App />)
  await openQuestionBank(user)
  const all = shownCount()
  await pick(user, 'Difficulty', 'Hard')
  const hard = shownCount()
  const firstHard = main().getAllByRole('button', { name: /^ACC-\d+/ })[0]
  const title = firstHard.querySelector('.font-medium.text-ink-strong')!.textContent!
  await user.click(
    within(firstHard.closest('li')!).getByRole('button', { name: /^Open question ACC-/ }),
  )

  // The page says how many filters are on; the menu says which (the card has where you are)
  expect(screen.getByText(`1 of ${hard}`)).toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'Filters, 1 on' }))
  const browsing = within(screen.getByRole('group', { name: 'Browsing' }))
  expect(browsing.getByRole('button', { name: 'Remove Hard' })).toBeInTheDocument()
  expect(browsing.queryByText(/ of /)).not.toBeInTheDocument()

  // Show all keeps the same question and walks the whole topic
  await user.click(browsing.getByRole('button', { name: 'Show all in Accounting' }))
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent(title)
  expect(screen.getByText(new RegExp(`^\\d+ of ${all}$`))).toBeInTheDocument()
  // Nothing is filtered now, so the panel has no line of them and no Show all
  expect(screen.queryByRole('group', { name: 'Browsing' })).not.toBeInTheDocument()
  expect(screen.queryByRole('button', { name: /^Show all/ })).not.toBeInTheDocument()

  // Back on the list, the filters are cleared too
  await user.click(screen.getByRole('button', { name: 'Back to Questions' }))
  await screen.findByRole('tab', { name: 'All questions' })
  expect(shownCount()).toBe(all)
}, 15_000)

test('the URL records where you are, so links and reloads land in the same place', async () => {
  const user = userEvent.setup()

  // A filtered list
  window.history.replaceState(null, '', '/questions?topic=valuation&difficulty=hard')
  const { unmount } = render(<App />)
  expect(await screen.findByRole('tab', { name: /^Valuation\d+$/ })).toHaveAttribute(
    'aria-selected',
    'true',
  )
  expect(await filterOption(user, 'Difficulty', 'Hard')).toHaveAttribute('aria-checked', 'true')

  // Filters write to the URL
  await pick(user, 'Score', 'Not Drilled')
  expect(window.location.search).toBe('?topic=valuation&difficulty=hard&score=none')

  // Opening a question adds a history entry; its back arrow is a real Back
  await user.click(main().getAllByRole('button', { name: /^Open question VAL-\d+/ })[0])
  expect(window.location.pathname).toMatch(/^\/questions\/VAL-\d+$/)
  await user.click(screen.getByRole('button', { name: 'Back to Questions' }))
  await waitFor(() => expect(window.location.pathname).toBe('/questions'))
  expect(window.location.search).toBe('?topic=valuation&difficulty=hard&score=none')
  unmount()

  // A shared link to one question opens it in its own topic
  window.history.replaceState(null, '', '/questions/VAL-3')
  const second = render(<App />)
  const crumb = within(await screen.findByRole('navigation', { name: 'Breadcrumb' }))
  expect(crumb.getByText('VAL-3')).toBeInTheDocument()
  expect(crumb.getByText('Valuation')).toBeInTheDocument()
  second.unmount()

  // Study sessions have addresses too
  window.history.replaceState(null, '', '/sessions/acc-fs-1')
  render(<App />)
  expect(screen.getByRole('navigation', { name: 'Breadcrumb' })).toHaveTextContent(
    'The Three Financial Statements',
  )
  // The AI Coach item opens its start screen, wherever in it you were
  await user.click(
    within(screen.getByRole('navigation', { name: 'Main' })).getByRole('button', {
      name: 'AI Coach',
    }),
  )
  expect(window.location.pathname).toBe('/coach')
})

test('revealing shows the key points; the full answer opens in place and other wordings sit under the question; the next question starts hidden', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions/ACC-1')
  render(<App />)
  const wordings = screen.getByRole('button', { name: 'Other wordings' })
  expect(wordings).toHaveAttribute('aria-expanded', 'false')
  const reveal = await screen.findByRole('button', { name: 'Reveal answer' })
  await user.click(reveal)
  expect(screen.getByRole('button', { name: 'Hide answer' })).toHaveAttribute(
    'aria-expanded',
    'true',
  )
  // The key points first, in one column: no tabs, the full answer a row below them
  const points = screen.getByRole('region', { name: 'Key points to remember' })
  expect(within(points).getAllByRole('listitem').length).toBeGreaterThanOrEqual(3)
  expect(screen.queryByRole('tablist', { name: 'Show' })).toBeNull()
  expect(screen.queryByRole('region', { name: 'Ideal answer' })).toBeNull()
  await user.click(screen.getByRole('button', { name: 'Full answer' }))
  expect(screen.getByRole('region', { name: 'Ideal answer' })).toBeInTheDocument()
  expect(points).toBeVisible()
  // Other wordings belong to the question: under its title, open or closed with the answer showing
  expect(screen.queryByRole('region', { name: 'Also asked as' })).toBeNull()
  await user.click(wordings)
  expect(wordings).toHaveAttribute('aria-expanded', 'true')
  expect(screen.getByRole('region', { name: 'Also asked as' })).toBeInTheDocument()
  expect(screen.getByRole('region', { name: 'Ideal answer' })).toBeInTheDocument()
  // Next is the main action now; the next question opens with its answer hidden
  await user.click(screen.getByRole('button', { name: /^Next question:/ }))
  expect(screen.getByRole('button', { name: 'Reveal answer' })).toHaveAttribute(
    'aria-expanded',
    'false',
  )
})

test('drilling a question in the side panel: answer, coaching and one retry, a result, then a handoff', async () => {
  resetProgress()
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions/ACC-5')
  render(<App />)
  await user.click(await screen.findByRole('button', { name: 'Ask Coach about this question' }))
  const drill = within(screen.getByRole('region', { name: 'Drill' }))
  // The interviewer opens with one of the question's wordings, picked at random
  const acc5 = questionByNumber('ACC-5')!
  const opening = [acc5.q, ...(acc5.variants ?? [])]
  expect(opening.some((w) => drill.queryByText(w))).toBe(true)

  const box = drill.getByRole('textbox', { name: 'Message' })
  // Short of a strong answer: coaching, then one more full attempt
  await user.type(box, 'Depreciation lowers net income but is not a cash outflow.{Enter}')
  expect(drill.getByText(/give me the whole answer again, start to finish/)).toBeInTheDocument()
  await user.type(
    box,
    'Depreciation lowers net income but is not a cash outflow; the cash went out earlier as capex in investing.{Enter}',
  )

  const result = within(drill.getByRole('region', { name: 'Drill result' }))
  // Written like a chat reply: the score out of 10 (and the first try's), what was missed, a
  // stronger version, and what to do next
  expect(result.getByText(/^Almost There/)).toBeInTheDocument()
  expect(result.getByText('First try: Shaky')).toBeInTheDocument()
  expect(result.getByText('What you missed')).toBeInTheDocument()
  expect(result.getByText('A stronger version would sound like:')).toBeInTheDocument()
  expect(result.getByRole('button', { name: /Try again/ })).toBeInTheDocument()

  // A question about this answer gets a focused reply
  await user.type(box, 'Why does the tax shield matter for depreciation?{Enter}')
  expect(drill.getByText(/The piece to land here/)).toBeInTheDocument()

  // Wandering off twice earns the study-session offer, which converts in place
  await user.type(box, 'What is the best city to live in as a banker?{Enter}')
  expect(drill.getByText(/Let's keep this to answering the question well/)).toBeInTheDocument()
  await user.type(box, 'And which bank has the best culture overall?{Enter}')
  await user.click(
    drill.getByRole('button', {
      name: 'Continue as study session: Depreciation, Capex & Intangibles',
    }),
  )
  const study = within(await screen.findByRole('region', { name: 'Study session' }))
  // No header or concept list: the coach's first line says which session this is
  expect(study.queryByRole('region', { name: 'Concepts in this session' })).not.toBeInTheDocument()
  expect(
    await study.findByText(
      /^OK, this question is covered in our Depreciation, Capex & Intangibles study session\. You can always find it under Study Sessions, but we'll start it right here\./,
    ),
  ).toBeInTheDocument()

  // The result is saved with the question's progress
  await user.click(study.getByRole('button', { name: 'Close Coach' }))
  const saved = JSON.parse(localStorage.getItem('question-progress')!)
  expect(lastScore(saved.drills[acc5.id])).toBe(7)
})

test('filters can change from the question page without leaving the question', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions/ACC-115?topic=accounting&difficulty=hard')
  render(<App />)
  const title = (await screen.findByRole('heading', { level: 1 })).textContent

  // Add a filter from the menu beside Contents
  await user.click(screen.getByRole('button', { name: 'Filters, 1 on' }))
  const panel = within(screen.getByRole('dialog', { name: 'Filters' }))
  const browsing = within(panel.getByRole('group', { name: 'Browsing' }))
  await user.click(
    within(panel.getByRole('group', { name: 'Score' })).getByRole('button', {
      name: 'Not Drilled',
    }),
  )
  expect(browsing.getByRole('button', { name: 'Remove Not Drilled' })).toBeInTheDocument()
  expect(window.location.search).toBe('?topic=accounting&difficulty=hard&score=none')
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent(title!)

  // Remove one from its chip
  await user.click(browsing.getByRole('button', { name: 'Remove Hard' }))
  expect(browsing.queryByRole('button', { name: 'Remove Hard' })).not.toBeInTheDocument()
  expect(window.location.search).toBe('?topic=accounting&score=none')
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent(title!)
})

test('search looks across every topic, current topic first, on both pages', async () => {
  const user = userEvent.setup()

  // Study Sessions: WACC isn't in Accounting, but Valuation covers it
  window.history.replaceState(null, '', '/sessions?topic=accounting&show=all&q=WACC')
  const { unmount } = render(<App />)
  expect(screen.getByText('No matches in Accounting.')).toBeInTheDocument()
  expect(screen.getByText('Also in other topics')).toBeInTheDocument()
  expect(screen.getByRole('heading', { level: 2, name: 'Valuation' })).toBeInTheDocument()
  unmount()

  // Question Bank: same idea, and a result from another topic opens in its own topic
  window.history.replaceState(null, '', '/questions?topic=accounting&q=WACC')
  render(<App />)
  // Only another topic's results get a heading (the open topic has its tab): no sentences
  expect(await screen.findByRole('heading', { level: 2, name: 'Valuation' })).toBeInTheDocument()
  expect(screen.queryByRole('heading', { level: 2, name: 'Accounting' })).not.toBeInTheDocument()
  expect(main().queryByText('Also in other topics')).not.toBeInTheDocument()
  expect(main().queryByText('No matches in Accounting.')).not.toBeInTheDocument()
  await user.click(main().getAllByRole('button', { name: /^Open question VAL-\d+/ })[0])
  expect(
    within(screen.getByRole('navigation', { name: 'Breadcrumb' })).getByText('Valuation'),
  ).toBeInTheDocument()
  expect(window.location.search).toContain('topic=valuation')
})

test('the search box beside Filters searches every topic, and says what emptied the list', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=accounting')
  render(<App />)
  const search = await screen.findByRole('searchbox', { name: 'Search all questions' })
  await user.type(search, 'WACC')
  expect(window.location.search).toBe('?topic=accounting&q=WACC')
  expect(main().getAllByRole('button', { name: /^VAL-\d+/ }).length).toBeGreaterThan(0)
  // The box shows the query, so there's no chip for it
  expect(main().queryByRole('button', { name: /^Remove/ })).not.toBeInTheDocument()

  // Nothing matches: an icon and the way out, not a sentence about the filters
  await user.clear(search)
  await user.click(main().getAllByRole('button', { name: 'Star question' })[0])
  await user.click(starredToggle())
  await user.type(search, 'zzzz')
  expect(main().getByText('No matching questions')).toBeInTheDocument()
  // Clearing the filters keeps the search
  await user.click(main().getByRole('button', { name: 'Clear filters' }))
  expect(starredToggle()).toHaveAttribute('aria-pressed', 'false')
  expect(search).toHaveValue('zzzz')
  expect(main().getByText('No matching questions')).toBeInTheDocument()
})

test('clearing a search keeps the topic you were on', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=valuation')
  render(<App />)
  const search = await screen.findByRole('searchbox', { name: 'Search all questions' })
  await user.type(search, 'WACC')
  expect(window.location.search).toBe('?topic=valuation&q=WACC')
  await user.clear(search)
  expect(window.location.search).toBe('?topic=valuation')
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

test('Mastered and Weak are your own tags, apart from the score', async () => {
  const user = userEvent.setup()
  resetProgress()
  // Drilled well, but a score never tags a question
  recordDrill(questionByNumber('ACC-6')!.id, { verdict: 'ready', points: ['hit', 'hit', 'hit'] })
  window.history.replaceState(null, '', '/questions?topic=accounting')
  render(<App />)
  await screen.findByRole('button', { name: /^ACC-5\D/ })
  const row = (n: string) =>
    within(screen.getByRole('button', { name: new RegExp(`^${n}\\D`) }).closest('li')!)
  const shown = () =>
    main()
      .getAllByRole('button', { name: /^ACC-\d+/ })
      .map((b) => b.textContent?.match(/^ACC-\d+/)?.[0])
  // The score shows on its row, read-only, as its ring
  expect(row('ACC-6').getByText(/^(Shaky|Almost There|Nailed It)$/, srOnly)).toBeInTheDocument()
  const tags = within(screen.getByRole('group', { name: 'Your tags' }))
  // Each says what it shows; Starred lives here only, not in the Filters menu too
  expect(tags.getByRole('button', { name: 'Mastered' })).toHaveAccessibleDescription(
    'Questions you marked mastered',
  )
  expect(tags.getByRole('button', { name: 'Weak' })).toHaveAccessibleDescription(
    'Questions you marked weak',
  )
  expect(tags.getByRole('button', { name: 'Starred' })).toHaveAccessibleDescription(
    'Your saved questions',
  )
  await openFilters(user)
  expect(main().queryByRole('menuitemcheckbox', { name: 'Starred' })).not.toBeInTheDocument()
  await user.keyboard('{Escape}')
  await user.click(tags.getByRole('button', { name: 'Mastered' }))
  expect(window.location.search).toContain('tag=mastered')
  expect(main().getByText('No questions marked Mastered yet.')).toBeInTheDocument()
  await user.click(tags.getByRole('button', { name: 'Mastered' }))

  // One tag at a time: Mastered replaces Weak
  const weak = row('ACC-5').getByRole('button', { name: 'Mark as weak' })
  const mastered = row('ACC-5').getByRole('button', { name: 'Mark as mastered' })
  await user.click(weak)
  expect(weak).toHaveAttribute('aria-pressed', 'true')
  await user.click(mastered)
  expect(mastered).toHaveAttribute('aria-pressed', 'true')
  expect(weak).toHaveAttribute('aria-pressed', 'false')
  await user.click(row('ACC-7').getByRole('button', { name: 'Mark as weak' }))

  // Weak and Mastered add up; the pressed buttons show it (no chip) and the score filter stays off
  await user.click(tags.getByRole('button', { name: 'Weak' }))
  expect(shown()).toEqual(['ACC-7'])
  await user.click(tags.getByRole('button', { name: 'Mastered' }))
  expect(shown()).toEqual(['ACC-5', 'ACC-7'])
  expect(new URLSearchParams(window.location.search).get('tag')).toBe('weak,mastered')
  expect(window.location.search).not.toContain('score=')
  expect(main().queryByRole('button', { name: 'Remove Mastered' })).not.toBeInTheDocument()
  // Untagging it takes it out of the view
  await user.click(row('ACC-5').getByRole('button', { name: 'Mark as mastered' }))
  expect(shown()).toEqual(['ACC-7'])
})

test('Rows keep their tag and show their last score', async () => {
  const user = userEvent.setup()
  resetProgress()
  recordDrill(questionByNumber('ACC-6')!.id, { verdict: 'ready', points: ['hit', 'hit', 'hit'] })
  window.history.replaceState(null, '', '/questions?topic=accounting')
  render(<App />)
  const row = (n: string) =>
    within(
      main()
        .getByRole('button', { name: new RegExp(`^${n}\\D`) })
        .closest('li')!,
    )
  await main().findByRole('button', { name: /^ACC-6\D/ })
  expect(row('ACC-6').getByText(/^(Shaky|Almost There|Nailed It)$/, srOnly)).toBeInTheDocument()
  const weak = row('ACC-1').getByRole('button', { name: 'Mark as weak' })
  await user.click(weak)
  expect(weak).toHaveAttribute('aria-pressed', 'true')
})

test('the Score filter finds questions by how their latest drill went', async () => {
  const user = userEvent.setup()
  resetProgress()
  recordDrill(questionByNumber('ACC-5')!.id, {
    verdict: 'needs-work',
    points: ['missed', 'partial', 'missed'],
  })
  window.history.replaceState(null, '', '/questions?topic=accounting')
  render(<App />)
  await screen.findByRole('button', { name: /^ACC-1\D/ })
  await pick(user, 'Score', 'Shaky')
  expect(window.location.search).toBe('?topic=accounting&score=shaky')
  expect(
    main()
      .getAllByRole('button', { name: /^ACC-\d+/ })
      .map((b) => b.textContent),
  ).toEqual([expect.stringMatching(/^ACC-5/)])
})

test('Study Sessions: For you points at sessions that teach your weak spots, without explaining it', async () => {
  resetProgress()
  // The same concept missed in two questions makes it a weak spot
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
  window.history.replaceState(null, '', '/sessions')
  render(<App />)
  const forYou = within(await screen.findByRole('region', { name: 'For you' }))
  // The session that teaches the missed concept is suggested, with no "Covers your weak spot" line
  const weakSession = findLesson(questionByNumber('ACC-6')!.lesson)!.lesson.title
  expect(await forYou.findByText(weakSession)).toBeInTheDocument()
  expect(forYou.queryByText(/your weak spot/)).not.toBeInTheDocument()
  // Cards say nothing about why they're suggested
  expect(forYou.queryByText(/^Teaches|Continue where/)).not.toBeInTheDocument()

  // Library cards don't mention weak spots or progress either
  expect(main().queryByText(/your weak spot/)).not.toBeInTheDocument()
  expect(main().queryByRole('progressbar')).not.toBeInTheDocument()
  expect(screen.queryByText('Core for Investment Banking')).not.toBeInTheDocument()
})

test('All questions puts the topics in order of how much they matter for the role', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=lbo')
  render(<App />)
  const tabs = () => within(screen.getByRole('tablist', { name: 'Topic' })).getAllByRole('tab')
  await screen.findByRole('tablist', { name: 'Topic' })
  // All comes first; each topic says how many questions it has
  expect(tabs()[0]).toHaveTextContent(/^All\d+$/)
  expect(tabs()[1]).toHaveTextContent(/^Accounting\d+$/)
  // Every topic can be browsed; your list (not a topic filter) is what narrows to what matters
  expect(tabs().find((t) => /^LBOs\d+$/.test(t.textContent!))).toHaveAttribute(
    'aria-selected',
    'true',
  )
  expect(main().queryByRole('button', { name: 'Core topics only' })).not.toBeInTheDocument()

  await user.selectOptions(main().getByRole('combobox', { name: 'Role' }), 'Sales & Trading')
  // Topics go by their short names, the full one on hover
  expect(tabs()[1]).toHaveTextContent(/^Corp Fin\d+$/)
  expect(tabs()[1]).toHaveAttribute('title', 'Corporate Finance / Markets')
})

test('the topic row starts with All, which lists every topic under its own heading', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=valuation')
  render(<App />)
  const tabs = () => within(screen.getByRole('tablist', { name: 'Topic' })).getAllByRole('tab')
  await screen.findByRole('tablist', { name: 'Topic' })
  const counts = tabs().map((t) => Number(t.textContent!.match(/\d+$/)))
  // All counts what every topic has, and the selected topic is still Valuation
  expect(tabs()[0]).toHaveTextContent(/^All\d+$/)
  expect(counts[0]).toBe(counts.slice(1).reduce((a, b) => a + b))
  expect(tabs()[0]).toHaveAttribute('aria-selected', 'false')

  await user.click(tabs()[0])
  expect(window.location.search).toBe('?topic=all')
  expect(tabs()[0]).toHaveAttribute('aria-selected', 'true')
  expect(shownCount()).toBe(counts[0])
  // The first page is all Accounting; the next carries on into the following topics, in the role's order
  await user.click(main().getByRole('button', { name: 'Next page' }))
  const headings = main()
    .getAllByRole('heading', { level: 2 })
    .map((h) => h.textContent)
  expect(headings.length).toBeGreaterThan(1)
  expect(headings).toEqual(chaptersFor('Investment Banking').slice(0, headings.length))

  // A search while on All looks in every topic, each headed, with no topic first
  await user.type(main().getByRole('searchbox', { name: 'Search all questions' }), 'wacc')
  expect(window.location.search).toBe('?topic=all&q=wacc')
  const found = main()
    .getAllByRole('heading', { level: 2 })
    .map((h) => h.textContent as Chapter)
  const roleOrder = chaptersFor('Investment Banking')
  expect(found.length).toBeGreaterThan(1)
  expect(found.map((c) => roleOrder.indexOf(c))).toEqual(
    found.map((c) => roleOrder.indexOf(c)).sort((a, b) => a - b),
  )
})

test('a question opened from All steps through every topic, and Back returns to All', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=all')
  render(<App />)
  await screen.findByRole('button', { name: /^Open question ACC-1$/ })
  const all = shownCount()
  await user.click(main().getAllByRole('button', { name: /^Open question ACC-1$/ })[0])
  expect(window.location.search).toBe('?topic=all')
  expect(screen.getByText(`1 of ${all}`)).toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'Back to Questions' }))
  await waitFor(() => expect(window.location.pathname).toBe('/questions'))
  expect(window.location.search).toBe('?topic=all')
  expect(
    within(screen.getByRole('tablist', { name: 'Topic' })).getAllByRole('tab')[0],
  ).toHaveAttribute('aria-selected', 'true')
})

test('All questions filters by how often a question is asked for the role', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=valuation')
  render(<App />)
  await screen.findByRole('button', { name: /^VAL-1\D/ })
  const all = shownCount()
  await pick(user, 'Frequency', 'Always asked')
  expect(window.location.search).toBe('?topic=valuation&tier=always')
  // Valuation's 15 always-asked questions for Investment Banking
  expect(shownCount()).toBe(15)
  expect(shownCount()).toBeLessThan(all)
  expect(main().getByRole('button', { name: 'Remove Always asked' })).toBeInTheDocument()
  // All questions also offers Rarely asked
  expect(await filterOption(user, 'Frequency', 'Rarely asked')).toBeInTheDocument()
})

test('Frequency, Difficulty and Score each take several options, and the filters narrow together', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=valuation')
  render(<App />)
  await screen.findByRole('button', { name: /^VAL-1\D/ }, { timeout: 5000 })
  await pick(user, 'Frequency', 'Always asked')
  const always = shownCount()
  // Often asked joins Always asked rather than replacing it
  await pick(user, 'Frequency', 'Often asked')
  expect(shownCount()).toBeGreaterThan(always)
  expect(main().getByRole('button', { name: 'Remove Always asked' })).toBeInTheDocument()
  expect(main().getByRole('button', { name: 'Remove Often asked' })).toBeInTheDocument()
  expect(new URLSearchParams(window.location.search).get('tier')).toBe('always,usually')
  // What's on shows under the facet's name in the menu
  await openFilters(user)
  expect(main().getByRole('menuitem', { name: /^Frequency/ })).toHaveTextContent(
    'Always asked, Often asked',
  )
  // Score takes two as well, and the facets narrow together: both of them, and the frequency
  const both = shownCount()
  await pick(user, 'Score', 'Not Drilled')
  await pick(user, 'Score', 'Shaky')
  expect(new URLSearchParams(window.location.search).get('score')).toBe('none,shaky')
  expect(shownCount()).toBe(both)
  await pick(user, 'Difficulty', 'Easy')
  expect(shownCount()).toBeLessThan(both)
  await pick(user, 'Difficulty', 'Medium')
  expect(new URLSearchParams(window.location.search).get('difficulty')).toBe('easy,medium')
  expect(shownCount()).toBe(both)
}, 15_000)

test('topic counts follow the filters and the search; a topic with none fades but still opens', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=accounting&difficulty=hard')
  render(<App />)
  await screen.findByRole('tab', { name: /^Accounting\d+$/ }, { timeout: 5000 })
  const topics = within(main().getByRole('tablist', { name: 'Topic' }))
  const count = (name: RegExp) =>
    Number(topics.getByRole('tab', { name }).textContent!.match(/\d+$/))
  const ib = 'Investment Banking'
  const hardIn = (topic: Chapter) =>
    TOPIC_QUESTIONS[topic].filter((x) => x.difficulty === 'hard' && askTierOf(ib, x) !== 'never')
      .length
  // The count is what picking the topic would show: this filter on, never-asked ones hidden
  expect(count(/^Accounting\d+$/)).toBe(hardIn('Accounting'))
  expect(count(/^Valuation\d+$/)).toBe(hardIn('Valuation'))
  expect(count(/^Accounting\d+$/)).toBe(shownCount())

  // Nothing is drilled, so Nailed It leaves every topic at 0: muted, yet each still opens
  await pick(user, 'Score', 'Nailed It')
  const valuation = topics.getByRole('tab', { name: /^Valuation0$/ })
  expect(valuation).not.toHaveAttribute('aria-disabled')
  expect(valuation).toHaveClass('text-muted')
  expect(topics.getByRole('tab', { name: /^Accounting0$/ })).toHaveAttribute(
    'aria-selected',
    'true',
  )
  await user.click(valuation)
  expect(window.location.search).toContain('topic=valuation')
  expect(topics.getByRole('tab', { name: /^Valuation0$/ })).toHaveAttribute('aria-selected', 'true')
  expect(topics.getByRole('tab', { name: /^Valuation0$/ })).not.toHaveClass('text-muted')

  // A search narrows every topic's count too
  await user.click(main().getByRole('button', { name: 'Remove Score Nailed It' }))
  await user.type(main().getByRole('searchbox', { name: 'Search all questions' }), 'WACC')
  await waitFor(() =>
    expect(topics.getByRole('tab', { name: /^Valuation\d+$/ })).toBeInTheDocument(),
  )
  expect(count(/^Valuation\d+$/)).toBeLessThan(hardIn('Valuation'))
  expect(count(/^Valuation\d+$/)).toBeGreaterThan(0)
})

test('All questions hides what is never asked for the role, one click from showing it', async () => {
  const user = userEvent.setup()
  const ib = 'Investment Banking'
  const never = (topic: Chapter) =>
    TOPIC_QUESTIONS[topic].filter((x) => askTierOf(ib, x) === 'never').length
  window.history.replaceState(null, '', '/questions?topic=accounting')
  render(<App />)
  await screen.findByRole('button', { name: /^ACC-1\D/ }, { timeout: 5000 })
  const asked = TOPIC_QUESTIONS.Accounting.length - never('Accounting')
  expect(shownCount()).toBe(asked)
  // One quiet toggle: an eye and how many; the sentence is its name
  expect(outside()).toHaveAccessibleName(
    `${never('Accounting')} questions outside your role are hidden. Show them`,
  )
  expect(outside()).toHaveTextContent(String(never('Accounting')))
  expect(main().queryAllByText(/^Not asked for/, srOnly)).toHaveLength(0)

  await user.click(outside())
  expect(window.location.search).toBe('?topic=accounting&outside=1')
  expect(shownCount()).toBe(TOPIC_QUESTIONS.Accounting.length)
  expect(outside()).toHaveAccessibleName(/^Showing questions outside your role too/)
  // Each row on the page is tagged exactly when its question is never asked for the role
  const rows = main().getAllByRole('button', { name: /^ACC-\d+/ })
  for (const button of rows) {
    const number = button.textContent!.match(/^ACC-\d+/)![0]
    const tagged = within(button.closest('li')!).queryByText(`Not asked for ${ib}`, srOnly)
    expect(!!tagged, number).toBe(askTierOf(ib, questionByNumber(number)!) === 'never')
  }
  expect(main().getAllByText(`Not asked for ${ib}`, srOnly).length).toBeGreaterThan(0)
  await user.click(outside())
  expect(window.location.search).toBe('?topic=accounting')
  expect(shownCount()).toBe(asked)
}, 15_000)

test('a search says how many matches are outside the role, and showing them tags them', async () => {
  const user = userEvent.setup()
  // MKT-42 is never asked in Investment Banking interviews
  window.history.replaceState(null, '', '/questions?topic=markets&q=MKT-42')
  render(<App />)
  expect(
    await main().findByRole(
      'button',
      { name: '1 more match outside your role. Show them' },
      { timeout: 5000 },
    ),
  ).toBeInTheDocument()
  expect(main().queryByRole('button', { name: /^MKT-42\D/ })).not.toBeInTheDocument()
  // Hidden from the topic chips' counts as well
  expect(main().getByRole('tab', { name: /^Corporate Finance \/ Markets, 0$/ })).toBeInTheDocument()

  await user.click(outside())
  expect(window.location.search).toContain('outside=1')
  const row = main()
    .getByRole('button', { name: /^MKT-42\D/ })
    .closest('li')!
  expect(within(row).getByText('Not asked for Investment Banking', srOnly)).toBeInTheDocument()
  expect(main().getByRole('tab', { name: /^Corporate Finance \/ Markets, 1$/ })).toBeInTheDocument()
})

const ibCount = (topic: Chapter, tiers: string[]) =>
  TOPIC_QUESTIONS[topic].filter((x) => tiers.includes(askTierOf('Investment Banking', x))).length

test('an old your-list link is All questions on the always- and often-asked, nothing outside the role', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?list=yours&topic=accounting')
  render(<App />)
  expect(await screen.findByRole('tab', { name: 'All questions' })).toHaveAttribute(
    'aria-selected',
    'true',
  )
  expect(screen.queryByRole('tab', { name: 'Your list' })).not.toBeInTheDocument()
  // The prep only: the role's rarely asked and unasked questions are not in it
  expect(shownCount()).toBe(ibCount('Accounting', ['always', 'usually']))
  expect(main().queryByRole('button', { name: /outside your role/ })).not.toBeInTheDocument()
  expect(await filterOption(user, 'Frequency', 'Always asked')).toHaveAttribute(
    'aria-checked',
    'true',
  )
  expect(
    within(main().getByRole('menu', { name: 'Frequency' })).getByRole('menuitemcheckbox', {
      name: 'Often asked',
    }),
  ).toHaveAttribute('aria-checked', 'true')

  // Rarely asked questions are practice, one filter option away
  await pick(user, 'Frequency', 'Always asked')
  await pick(user, 'Frequency', 'Often asked')
  await pick(user, 'Frequency', 'Rarely asked')
  expect(ibCount('Accounting', ['sometimes'])).toBeGreaterThan(0)
  expect(shownCount()).toBe(ibCount('Accounting', ['sometimes']))
  const row = main()
    .getAllByRole('button', { name: /^ACC-\d+/ })[0]
    .closest('li')!
  expect(within(row).getByText('Rarely asked', srOnly)).toBeInTheDocument()
})

test("the Question Bank opens on All questions; the role's list is what is asked most", async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions')
  render(<App />)
  expect(await screen.findByRole('tab', { name: 'All questions' })).toHaveAttribute(
    'aria-selected',
    'true',
  )
  expect(screen.queryByRole('tab', { name: 'Drills' })).not.toBeInTheDocument()
  // The first topic, by number, after All
  const topics = within(main().getByRole('tablist', { name: 'Topic' }))
  expect(topics.getAllByRole('tab')[1]).toHaveAttribute('aria-selected', 'true')
  expect(topics.getAllByRole('tab')[1]).toHaveTextContent(/^Accounting\d+$/)
  // Frequency narrows it to the role's list, and the role decides the list
  await pick(user, 'Frequency', 'Always asked')
  expect(window.location.search).toBe('?topic=accounting&tier=always')
  expect(shownCount()).toBe(ibCount('Accounting', ['always']))
  await user.click(main().getAllByRole('button', { name: /^Open question ACC-1$/ })[0])
  expect(window.location.pathname).toBe('/questions/ACC-1')
  expect(window.location.search).toBe('?topic=accounting&tier=always')
  await user.click(screen.getByRole('button', { name: /^Next question:/ }))
  expect(window.location.pathname).toBe('/questions/ACC-2')
  await user.click(screen.getByRole('button', { name: 'Back to Questions' }))
  await waitFor(() => expect(window.location.pathname).toBe('/questions'))
  await user.selectOptions(main().getByRole('combobox', { name: 'Role' }), 'Corporate FP&A')
  expect(shownCount()).toBe(
    TOPIC_QUESTIONS.Accounting.filter((x) => askTierOf('Corporate FP&A', x) === 'always').length,
  )
})

test('an old Drills link opens All questions', async () => {
  window.history.replaceState(null, '', '/questions?list=drills')
  render(<App />)
  expect(await screen.findByRole('tab', { name: 'All questions' })).toHaveAttribute(
    'aria-selected',
    'true',
  )
  expect(
    within(main().getByRole('tablist', { name: 'Topic' })).getAllByRole('tab')[1],
  ).toHaveTextContent(/^Accounting\d+$/)
})

test('topic tabs are one Tab stop, moved through with the arrow keys', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=accounting')
  render(<App />)
  const tabs = within(await main().findByRole('tablist', { name: 'Topic' })).getAllByRole('tab')
  // Accounting, after All, is selected, so it is the one Tab stop
  expect(tabs[0]).toHaveTextContent(/^All\d+$/)
  expect(tabs.filter((t) => t.tabIndex === 0)).toEqual([tabs[1]])
  tabs[0].focus()
  await user.keyboard('{ArrowRight}')
  expect(tabs[1]).toHaveFocus()
  await user.keyboard('{End}')
  expect(tabs.at(-1)).toHaveFocus()
  await user.keyboard('{ArrowRight}')
  expect(tabs[0]).toHaveFocus()
  await user.keyboard('{ArrowLeft}{Enter}')
  const fresh = () => within(main().getByRole('tablist', { name: 'Topic' })).getAllByRole('tab')
  expect(fresh().at(-1)).toHaveAttribute('aria-selected', 'true')

  // The Tab stop follows focus: arrowing back from the selected tab, Tab leaves the list at once,
  // and coming back lands on the selected tab
  await user.keyboard('{ArrowLeft}')
  expect(fresh().at(-2)).toHaveFocus()
  await user.tab()
  expect(main().getByRole('tablist', { name: 'Topic' })).not.toContainElement(
    document.activeElement as HTMLElement,
  )
  await user.tab({ shift: true })
  expect(fresh().at(-1)).toHaveFocus()
  expect(fresh().filter((t) => t.tabIndex === 0)).toEqual([fresh().at(-1)])
})

test('Paper LBO is a Questions tab: estimates are checked, kept across visits, then the next case', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions')
  render(<App />)
  const tabs = await screen.findByRole('tablist', { name: 'Questions' })
  // (A long name sits in the tab's first span; a phone's short name follows it)
  expect(
    within(tabs)
      .getAllByRole('tab')
      .map((t) => t.querySelector('span')?.textContent ?? t.textContent),
  ).toEqual(['All questions', 'My questions', 'Sets', 'Paper LBO', 'Brain Teasers'])
  await user.click(within(tabs).getByRole('tab', { name: 'Paper LBO' }))
  // Under the same title and tabs, with its tab selected, and no frame: it is part of the app
  expect(window.location.pathname).toBe('/paper-lbo')
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Questions')
  expect(screen.getByRole('tab', { name: 'Paper LBO' })).toHaveAttribute('aria-selected', 'true')
  expect(document.querySelector('iframe')).toBeNull()
  // The baseline case: $1,000m in, $400m equity; out at $1,100m less $300m debt: 2.00×, 14.87%
  expect(screen.getByText('$100m EBITDA')).toBeInTheDocument()
  await user.type(screen.getByLabelText('Estimated MOIC'), '2')
  await user.type(screen.getByLabelText('Estimated IRR'), '20')
  // Kept on this device: leaving and coming back finds the estimates
  await user.click(screen.getByRole('tab', { name: 'Sets' }))
  act(() => window.history.back())
  expect(await screen.findByLabelText('Estimated MOIC')).toHaveValue('2')
  await user.click(screen.getByRole('button', { name: 'Check answer' }))
  const solution = screen.getByRole('region', { name: 'Solution' })
  await waitFor(() => expect(solution).toHaveFocus())
  // The returns lead
  expect(solution.querySelector('dl')).toHaveTextContent(/^MOIC2\.00×Annual IRR14\.87%$/)
  const grades = within(solution).getByRole('status', { name: 'Your estimates' })
  expect(grades).toHaveTextContent('Your MOIC: 2.00×Within range')
  expect(grades).toHaveTextContent('Your IRR: 20.00%Review the annual return.')
  await user.click(within(solution).getByRole('button', { name: 'Next case' }))
  expect(screen.getByText('$80m EBITDA')).toBeInTheDocument()
  expect(screen.getByLabelText('Estimated MOIC')).toHaveValue('')
})
