import { act, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { questionByNumber } from '@/data/questions'
import { type Chapter } from '@/data/curriculum'
import { TOPIC_QUESTIONS } from '@/data/questionIndex'
import { askTierOf } from '@/data/relevance'
import {
  filterOption,
  openFilters,
  ibCount,
  main,
  outside,
  pick,
  shownCount,
  srOnly,
} from '@/test/app'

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
