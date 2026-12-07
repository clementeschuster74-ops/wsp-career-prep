import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { lastScore, resetProgress } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { filterOption, main, openQuestionBank, pick, shownCount, starredToggle } from '@/test/app'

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
