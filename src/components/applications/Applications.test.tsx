import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Applications } from './Applications'
import { dayKey } from '@/data/activity'
import { dayLabel } from '@/data/applications'
import type { FeedPosting } from '@/data/jobFeeds'

// Two Goldman Sachs postings on its careers site, the newest opened three days ago.
const opened = dayKey(Date.now() - 3 * 86_400_000)
const feed: { postings: FeedPosting[] } = { postings: [] }
vi.mock('@/data/jobFeeds', () => ({
  useJobFeeds: () => ({ postings: feed.postings }),
  postingsFor: (all: FeedPosting[], firm: string, program: string) =>
    all.filter((p) => p.firm === firm && p.program === program),
}))
const posting = (id: string, role: string, opened: string | null): FeedPosting => ({
  id,
  firm: 'Goldman Sachs',
  program: 'sa-2027',
  role,
  url: `https://higher.gs.com/roles/${id}`,
  location: 'New York',
  opened,
  closes: null,
  closed: false,
})

test('a status set in one program is saved there, filtered by, and gone when set back', async () => {
  const user = userEvent.setup()
  window.history.replaceState(null, '', '/applications')
  render(<Applications />)
  // Every tier starts open, like Trackr's
  expect(screen.getByRole('button', { name: /Regionals/ })).toHaveAttribute('aria-expanded', 'true')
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
  ).toEqual(['Bulge Bracket', 'Goldman Sachs'])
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

test('postings from a careers site fill the cells the student left empty', async () => {
  const user = userEvent.setup()
  feed.postings = [
    posting('1', 'Investment Banking Summer Analyst', opened),
    posting('2', 'Global Markets Summer Analyst', null),
    { ...posting('3', '2027 Summer Analyst', null), firm: 'LionTree' },
  ]
  localStorage.removeItem('applications')
  window.history.replaceState(null, '', '/applications')
  const { unmount } = render(<Applications />)
  const row = screen.getByRole('rowheader', { name: 'Goldman Sachs' }).closest('tr')!
  expect(
    within(row).getByRole('link', { name: /Investment Banking Summer Analyst/ }),
  ).toHaveAttribute('href', 'https://higher.gs.com/roles/1')
  expect(within(row).getByText(dayLabel(opened))).toBeInTheDocument()
  expect(screen.getByRole('link', { name: /2027 Summer Analyst/ })).toBeInTheDocument()
  // The firm's other posting folds under its row, like Trackr's
  expect(screen.queryByRole('link', { name: /Global Markets/ })).toBeNull()
  await user.click(within(row).getByRole('button', { name: 'All 2 postings at Goldman Sachs' }))
  expect(screen.getByRole('link', { name: /Global Markets Summer Analyst/ })).toHaveAttribute(
    'href',
    'https://higher.gs.com/roles/2',
  )
  unmount()

  // The student's own program name wins over the feed's, and never links to another program
  localStorage.setItem(
    'applications',
    JSON.stringify({
      v: 2,
      items: [{ id: 'a1', firm: 'Goldman Sachs', program: 'sa-2027', role: 'My own name' }],
    }),
  )
  window.dispatchEvent(new StorageEvent('storage', { key: 'applications' }))
  render(<Applications />)
  const mine = screen.getByRole('rowheader', { name: 'Goldman Sachs' }).closest('tr')!
  expect(within(mine).getByText('My own name')).toBeInTheDocument()
  expect(within(mine).queryByRole('link', { name: /My own name/ })).toBeNull()
  expect(within(mine).queryByText(/Investment Banking Summer Analyst/)).toBeNull()
})

test('an entry at a firm the tracker doesn’t list stays saved, though not shown', async () => {
  const user = userEvent.setup()
  feed.postings = []
  localStorage.setItem(
    'applications',
    JSON.stringify({
      v: 2,
      items: [{ id: 'x1', firm: 'Small Advisory Co', program: 'sa-2027', stage: 'applied' }],
    }),
  )
  window.dispatchEvent(new StorageEvent('storage', { key: 'applications' }))
  window.history.replaceState(null, '', '/applications')
  render(<Applications />)
  expect(screen.queryByText('Small Advisory Co')).toBeNull()
  await user.click(screen.getByRole('button', { name: 'My status, Lazard: Not Applied' }))
  await user.click(screen.getByRole('menuitemradio', { name: 'Interested' }))
  const saved = JSON.parse(localStorage.getItem('applications')!).items as { firm: string }[]
  expect(saved.map((a) => a.firm).sort()).toEqual(['Lazard', 'Small Advisory Co'])
})

test("a star leading a firm's row follows it: pressed when on, kept with its entry, reachable by keyboard", async () => {
  const user = userEvent.setup()
  feed.postings = []
  localStorage.removeItem('applications')
  window.dispatchEvent(new StorageEvent('storage', { key: 'applications' }))
  window.history.replaceState(null, '', '/applications')
  render(<Applications />)
  const saved = () => JSON.parse(localStorage.getItem('applications')!).items
  const off = screen.getByRole('button', { name: 'Star Evercore' })
  expect(off).toHaveAttribute('aria-pressed', 'false')
  // The star leads the row, before its status; the row's name is the firm alone
  const row = screen.getByRole('rowheader', { name: 'Evercore' }).closest('tr')!
  expect(row.cells[0]).toContainElement(off)
  off.focus()
  await user.keyboard('{Enter}')
  const on = screen.getByRole('button', { name: 'Star Evercore', pressed: true })
  expect(on).toHaveAttribute('aria-pressed', 'true')
  expect(saved()).toMatchObject([{ firm: 'Evercore', program: 'sa-2027', starred: true }])
  // Another firm's star is its own
  expect(screen.getByRole('button', { name: 'Star Lazard' })).toHaveAttribute(
    'aria-pressed',
    'false',
  )
  // A starred entry stays when its status goes back to Not applied
  await user.click(screen.getByRole('button', { name: 'My status, Evercore: Not Applied' }))
  await user.click(screen.getByRole('menuitemradio', { name: 'Interested' }))
  await user.click(screen.getByRole('button', { name: 'My status, Evercore: Interested' }))
  await user.keyboard('{End}{Enter}')
  expect(saved()).toMatchObject([{ firm: 'Evercore', stage: 'not-applied', starred: true }])
  // Unstarring takes the star off and keeps the entry
  await user.click(screen.getByRole('button', { name: 'Star Evercore', pressed: true }))
  expect(screen.getByRole('button', { name: 'Star Evercore' })).toHaveAttribute(
    'aria-pressed',
    'false',
  )
  expect(saved()).toHaveLength(1)
  expect('starred' in saved()[0]).toBe(false)
})
