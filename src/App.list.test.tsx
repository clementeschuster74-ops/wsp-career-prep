import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { resetProgress } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questionIndex'
import {
  filterOption,
  openFilters,
  main,
  openQuestionBank,
  outside,
  pick,
  shownCount,
  srOnly,
  starredToggle,
} from '@/test/app'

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
