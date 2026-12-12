import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import App from '@/App'
import { resetProgress, toggleStar } from '@/data/progress'
import { questionByNumber } from '@/data/questions'

test('under the Starred filter, Previous and Next keep their place when the open question stops matching', async () => {
  resetProgress()
  for (const n of ['ACC-1', 'ACC-2', 'ACC-3']) toggleStar(questionByNumber(n)!.id)
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=accounting&starred=1')
  render(<App />)
  const main = () => within(screen.getByRole('main'))
  await user.click(await main().findByRole('button', { name: 'Open question ACC-1' }))
  expect(window.location.pathname).toBe('/questions/ACC-1')

  // Unstarring the open question takes it out of the Starred list, but not out of the walk
  await user.click(main().getByRole('button', { name: 'Unstar question' }))
  const steps = () => within(screen.getByRole('navigation', { name: 'Previous and next question' }))
  await user.click(steps().getByRole('button', { name: /^Next question: / }))
  await waitFor(() => expect(window.location.pathname).toBe('/questions/ACC-2'))

  // Back goes to the question just left, not past it
  await user.click(steps().getByRole('button', { name: /^Back to the previous question: / }))
  await waitFor(() => expect(window.location.pathname).toBe('/questions/ACC-1'))
})

test('a searched list keeps the rows that stay and ends with every row of its page', async () => {
  resetProgress()
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/questions?topic=all')
  const app = render(<App />)
  const main = () => within(screen.getByRole('main'))
  const rows = () => main().getAllByRole('button', { name: /^Open question / })
  const names = () => rows().map((row) => row.getAttribute('aria-label')!)
  await main().findByRole('button', { name: 'Open question ACC-1' })
  expect(rows()).toHaveLength(50)
  const before = new Map(rows().map((row) => [row.getAttribute('aria-label'), row]))

  // New rows come a screen at a time: in the end the page is whole.
  await user.type(main().getByRole('searchbox', { name: 'Search all questions' }), 'eb')
  await waitFor(() => expect(rows()).toHaveLength(50))
  const listed = names()
  // A row both lists have is the same element: it wasn't drawn again.
  const kept = rows().filter((row) => before.get(row.getAttribute('aria-label')) === row)
  expect(kept.length).toBeGreaterThan(0)
  expect(kept).toHaveLength(listed.filter((name) => before.has(name)).length)

  // The same rows in the same order as the list opened on that search, which draws at once.
  app.unmount()
  render(<App />)
  await main().findByRole('button', { name: listed[0] })
  expect(names()).toEqual(listed)
})
