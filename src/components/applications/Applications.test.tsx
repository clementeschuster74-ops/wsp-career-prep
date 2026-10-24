import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Applications } from './Applications'

test('a status set in one program is saved there, filtered by, and gone when set back', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/applications')
  render(<Applications />)
  // More banks starts folded; the main tiers are open
  expect(screen.getByRole('button', { name: /More banks/ })).toHaveAttribute(
    'aria-expanded',
    'false',
  )
  await user.click(screen.getByRole('tab', { name: 'Summer Analyst 2028' }))
  expect(window.location.search).toBe('?program=sa-2028')
  await user.click(screen.getByRole('button', { name: 'My status, Goldman Sachs: Not Applied' }))
  await user.click(screen.getByRole('menuitemradio', { name: 'Offer Received' }))
  // The menu closes back to the status, now Offer
  expect(
    screen.getByRole('button', { name: 'My status, Goldman Sachs: Offer Received' }),
  ).toHaveFocus()
  expect(JSON.parse(localStorage.getItem('applications')!).items).toMatchObject([
    { firm: 'Goldman Sachs', program: 'sa-2028', stage: 'offer' },
  ])
  // Filtered to Offer, only that firm's tier is left
  await user.click(screen.getByRole('button', { name: 'My status No filters applied' }))
  await user.click(screen.getByRole('menuitemcheckbox', { name: 'Offer Received' }))
  await user.click(screen.getByRole('menuitemcheckbox', { name: 'Assessment Centre' }))
  await user.keyboard('{Escape}')
  expect(window.location.search).toBe('?program=sa-2028&status=superday%2Coffer')
  const table = screen.getByRole('table', { name: 'Summer Analyst 2028' })
  expect(
    within(table)
      .getAllByRole('rowheader')
      .map((h) => h.textContent),
  ).toEqual(['Bulge Bracket1', 'Details for Goldman Sachs'])
  // Another program has its own statuses
  await user.click(screen.getByRole('tab', { name: 'Summer Analyst 2027' }))
  expect(
    screen.getByRole('heading', { name: /Nothing in Summer Analyst 2027/ }),
  ).toBeInTheDocument()
  // Back to Not applied with nothing else written, the entry goes
  await user.click(screen.getByRole('tab', { name: 'Summer Analyst 2028' }))
  await user.click(screen.getByRole('button', { name: 'My status, Goldman Sachs: Offer Received' }))
  await user.keyboard('{End}{Enter}')
  expect(JSON.parse(localStorage.getItem('applications')!).items).toEqual([])
})
