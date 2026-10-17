import { render, renderHook, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { dayNumber, groupItFor, orderUpFor } from '@/data/games'
import { recordGame, resetProgress, useProgress } from '@/data/progress'
import { TOPIC_QUESTIONS } from '@/data/questions'
import { BrainTeasers } from './BrainTeasers'

// Friday 2026-10-09, in the fifth week of the games
const DAY = '2026-10-09'
const progress = () => renderHook(() => useProgress()).result.current
const region = (name: string) => within(screen.getByRole('region', { name }))

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'], now: new Date(2026, 9, 9, 12) })
  resetProgress()
})
afterEach(() => vi.useRealTimers())

test('the week: a card a day for each game, today outlined, later days locked, earlier weeks behind the arrows', async () => {
  const user = userEvent.setup()
  recordGame('group-it', '2026-10-07', { solved: true, mistakes: 0 })
  recordGame('group-it', '2026-10-06', { solved: false, mistakes: 4 })
  render(<BrainTeasers />)
  expect(screen.getByRole('heading', { name: 'Brain Teasers' })).toBeInTheDocument()
  const groupIt = region('Group It')
  expect(groupIt.getAllByRole('button')).toHaveLength(7)
  expect(region('Order Up').getAllByRole('button')).toHaveLength(7)
  expect(groupIt.getByRole('button', { name: /Fri Oct 9, today/ })).toHaveAttribute(
    'aria-current',
    'date',
  )
  expect(groupIt.getByRole('button', { name: /Wed Oct 7, Solved, no mistakes/ })).toBeEnabled()
  expect(groupIt.getByRole('button', { name: /Tue Oct 6, Not solved/ })).toBeEnabled()
  expect(groupIt.getByRole('button', { name: /Mon Oct 5, not played yet/ })).toBeEnabled()
  expect(groupIt.getByRole('button', { name: /Sat Oct 10, not open yet/ })).toBeDisabled()
  expect(groupIt.getByText('Perfect')).toBeInTheDocument()
  expect(groupIt.getByText('Missed')).toBeInTheDocument()

  // Back a week, and back to this one
  expect(screen.getByRole('button', { name: 'Later week' })).toHaveAttribute(
    'aria-disabled',
    'true',
  )
  await user.click(screen.getByRole('button', { name: 'Earlier week' }))
  expect(screen.getByText('Sep 28 to Oct 4')).toBeInTheDocument()
  for (const b of region('Group It').getAllByRole('button')) expect(b).toBeEnabled()
  await user.click(screen.getByRole('button', { name: 'Back to This Week' }))
  expect(screen.getByText('This week')).toBeInTheDocument()
})

test('the first week has no earlier one, and an unknown week or a day not open yet falls back', async () => {
  const user = userEvent.setup()
  const { unmount } = render(<BrainTeasers view={{ week: '2026-09-07' }} onView={() => {}} />)
  expect(screen.getByText('Sep 7 to 13')).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Earlier week' })).toHaveAttribute(
    'aria-disabled',
    'true',
  )
  unmount()
  render(<BrainTeasers view={{ week: '1999-01-04' }} onView={() => {}} />)
  expect(screen.getByText('This week')).toBeInTheDocument()
  // A closed day opens today's game instead
  const onView = vi.fn()
  render(<BrainTeasers view={{ game: 'group-it', day: '2030-01-01' }} onView={onView} />)
  await user.click(screen.getByRole('button', { name: 'Brain Teasers' }))
  expect(onView).toHaveBeenCalledWith({ week: undefined })
  expect(screen.getByText('Friday, Oct 9')).toBeInTheDocument()
})

test('Group It: one away, a repeated guess is free, finding the four groups is saved with the mistake', async () => {
  const user = userEvent.setup()
  const { puzzle } = groupItFor(dayNumber(DAY))
  const [a, b, c, d] = puzzle.groups
  render(<BrainTeasers />)
  await user.click(region('Group It').getByRole('button', { name: /today/ }))
  expect(screen.getByRole('heading', { name: 'Group It' })).toHaveFocus()

  const pick = async (words: string[]) => {
    for (const w of words) await user.click(screen.getByRole('button', { name: w }))
  }
  expect(screen.getByRole('button', { name: 'Submit' })).toBeDisabled()
  // Three of one group and one from another
  await pick([...a.words.slice(0, 3), b.words[0]])
  expect(screen.getByRole('button', { name: a.words[0] })).toHaveAttribute('aria-pressed', 'true')
  await user.click(screen.getByRole('button', { name: 'Submit' }))
  expect(screen.getByRole('status')).toHaveTextContent('One away…')
  expect(screen.getByText('3 of 4')).toBeInTheDocument()
  // The same guess again is not a second mistake
  await user.click(screen.getByRole('button', { name: 'Deselect All' }))
  expect(screen.getByRole('button', { name: a.words[0] })).toHaveAttribute('aria-pressed', 'false')
  await pick([...a.words.slice(0, 3), b.words[0]])
  await user.click(screen.getByRole('button', { name: 'Submit' }))
  expect(screen.getByRole('status')).toHaveTextContent('You already tried that one.')
  expect(screen.getByText('3 of 4')).toBeInTheDocument()

  await user.click(screen.getByRole('button', { name: 'Deselect All' }))
  for (const g of [a, b, c, d]) {
    await pick(g.words)
    await user.click(screen.getByRole('button', { name: 'Submit' }))
  }
  expect(progress().games[`group-it:${DAY}`]).toMatchObject({ solved: true, mistakes: 1 })
  // Every group shows with why, and the result
  expect(screen.getByText('Solved, 1 mistake')).toBeInTheDocument()
  for (const g of puzzle.groups) expect(screen.getByText(g.why)).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: 'Submit' })).not.toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: 'Back to Brain Teasers' }))
  expect(screen.getByRole('heading', { name: 'Brain Teasers' })).toHaveFocus()
  expect(
    screen.getByRole('button', { name: /Fri Oct 9, today, Solved, 1 mistake/ }),
  ).toBeInTheDocument()
})

test('Group It: four mistakes end it with the groups shown, and a played day opens on its result', async () => {
  const user = userEvent.setup()
  const { puzzle } = groupItFor(dayNumber(DAY))
  const { unmount } = render(<BrainTeasers view={{ game: 'group-it' }} onView={() => {}} />)
  // Four different guesses with one term from each group: never a group, never one away
  for (let k = 0; k < 4; k++) {
    for (const g of puzzle.groups)
      await user.click(screen.getByRole('button', { name: g.words[k] }))
    await user.click(screen.getByRole('button', { name: 'Submit' }))
    if (k < 3) await user.click(screen.getByRole('button', { name: 'Deselect All' }))
  }
  expect(progress().games[`group-it:${DAY}`]).toMatchObject({ solved: false, mistakes: 4 })
  expect(screen.getByText('Out of mistakes. Here are the groups.')).toBeInTheDocument()
  for (const g of puzzle.groups) expect(screen.getByText(g.label)).toBeInTheDocument()
  unmount()
  // Coming back the same day shows the result rather than a new game
  render(<BrainTeasers view={{ game: 'group-it' }} onView={() => {}} />)
  expect(screen.getByText('Out of mistakes. Here are the groups.')).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: 'Shuffle' })).not.toBeInTheDocument()
})

test('Group It: Shuffle keeps the same sixteen terms', async () => {
  const user = userEvent.setup()
  render(<BrainTeasers view={{ game: 'group-it' }} onView={() => {}} />)
  const terms = () =>
    within(screen.getByRole('group', { name: 'Terms' }))
      .getAllByRole('button')
      .map((b) => b.textContent)
  const before = terms()
  Date.now = () => 12345
  await user.click(screen.getByRole('button', { name: 'Shuffle' }))
  expect([...terms()].sort()).toEqual([...before].sort())
  expect(terms()).not.toEqual(before)
})

test('Order Up: steps go in order with Undo, Check marks them, and finishing saves the day', async () => {
  const user = userEvent.setup()
  const rounds = orderUpFor(
    'Investment Banking',
    dayNumber(DAY),
    Object.values(TOPIC_QUESTIONS).flat(),
  )
  render(<BrainTeasers view={{ game: 'order-up' }} onView={() => {}} />)
  expect(screen.getByRole('status', { name: /Loading/ })).toBeInTheDocument()
  expect(await screen.findByText(/Question 1 of 3/)).toBeInTheDocument()

  const step = (text: string) => screen.getByRole('button', { name: text })
  for (const [n, r] of rounds.entries()) {
    expect(screen.getByText(`“${r.question.q}”`)).toBeInTheDocument()
    const check = screen.getByRole('button', { name: 'Check' })
    expect(check).toBeDisabled()
    // Round one: put the first step in the wrong place, undo it, and place them all right
    if (n === 0) {
      const wrong = r.steps.at(-1)!
      await user.click(step(wrong))
      expect(
        within(screen.getByRole('list', { name: 'Your order' })).getByText(wrong),
      ).toBeInTheDocument()
      await user.click(screen.getByRole('button', { name: 'Undo' }))
      expect(screen.getByRole('button', { name: 'Undo' })).toBeDisabled()
      expect(step(wrong)).toBeInTheDocument()
    }
    // Round two: swap the first two steps, so the Check calls two out of place
    const order = n === 1 ? [r.steps[1], r.steps[0], ...r.steps.slice(2)] : r.steps
    for (const s of order) await user.click(step(s))
    expect(screen.queryByRole('group', { name: 'Steps to place' })).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Check' })).toHaveFocus()
    await user.click(screen.getByRole('button', { name: 'Check' }))
    expect(screen.getByRole('status')).toHaveTextContent(n === 1 ? '2 of ' : 'All in order.')
    if (n === 1) expect(screen.getByText(`Should be: ${r.steps[0]}`)).toBeInTheDocument()
    await user.click(
      screen.getByRole('button', { name: n === 2 ? 'See Results' : 'Next Question' }),
    )
  }
  expect(progress().games[`order-up:${DAY}`]).toMatchObject({ solved: false, mistakes: 2 })
  expect(screen.getByText('2 steps out of place')).toBeInTheDocument()
  // Each answer links to its question
  for (const r of rounds) expect(screen.getByText(`“${r.question.q}”`)).toBeInTheDocument()
  await user.click(screen.getAllByRole('button', { name: 'Drill this question' })[0])
  expect(window.location.pathname).toBe(`/questions/${rounds[0].question.number}`)
  expect(window.location.search).toContain('drill=1')
})

test('Order Up: reopening a played day shows its answers and result, not a new game', async () => {
  recordGame('order-up', DAY, { solved: false, mistakes: 3 })
  render(<BrainTeasers view={{ game: 'order-up' }} onView={() => {}} />)
  expect(await screen.findByText('3 steps out of place')).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: 'Check' })).not.toBeInTheDocument()
  await waitFor(() =>
    expect(screen.getAllByRole('button', { name: 'Drill this question' })).toHaveLength(3),
  )
})
