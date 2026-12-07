import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { recordDrill, resetProgress } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { chaptersFor, type Chapter } from '@/data/curriculum'
import { findLesson } from '@/data/sessions'
import { filterOption, openFilters, main, pick, shownCount, srOnly } from '@/test/app'

test('Mastered and Weak are your own tags, apart from the score', async () => {
  const user = userEvent.setup()
  resetProgress()
  // Drilled well, but a score never tags a question
  recordDrill(questionByNumber('ACC-6')!.id, { verdict: 'ready', points: ['hit', 'hit', 'hit'] })
  window.history.replaceState(null, '', '/questions?topic=accounting')
  render(<App />)
  // The file's first render waits for the list's lazy chunk
  await screen.findByRole('button', { name: /^ACC-5\D/ }, { timeout: 10_000 })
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
}, 15_000)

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
