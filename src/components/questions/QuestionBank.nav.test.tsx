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
