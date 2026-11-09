import { act, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { StorageNotice } from './StorageNotice'
import { toggleStar } from '@/data/progress'
import { downloadBackup } from '@/lib/backupFile'

vi.mock('@/lib/backupFile', () => ({ downloadBackup: vi.fn() }))

test('progress held only in this tab says so, with a backup to keep it, and can be dismissed for the tab', async () => {
  const user = userEvent.setup()
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  render(<StorageNotice />)
  expect(screen.queryByRole('alert')).toBeNull()
  const stored = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new DOMException('full', 'QuotaExceededError')
  })
  await act(async () => toggleStar('a'))

  // What is at risk, and the way out: the backup holds the study progress, as the notice says
  const notice = await screen.findByRole('alert')
  expect(notice).toHaveTextContent('Your study progress isn’t being saved in this browser.')
  expect(notice).toHaveTextContent('Closing or reloading this tab loses what’s new.')
  expect(notice).toHaveTextContent('restore it from Progress later')
  // A card over the foot of the window, so it pushes nothing; both buttons are 44px tall. Not
  // mx-auto: index.css gives a workspace child with that class the 1120px page column, over its
  // own max-width
  expect(notice).toHaveClass('fixed', 'max-w-[560px]')
  expect(notice).not.toHaveClass('mx-auto')
  const download = screen.getByRole('button', { name: 'Download backup' })
  const dismiss = screen.getByRole('button', { name: 'Dismiss' })
  expect(download).toHaveClass('min-h-11')
  expect(dismiss).toHaveClass('min-h-11')
  await user.click(download)
  expect(downloadBackup).toHaveBeenCalledOnce()

  // Dismissed, it stays away, even after another save fails
  await user.click(dismiss)
  expect(screen.queryByRole('alert')).toBeNull()
  await act(async () => toggleStar('b'))
  expect(screen.queryByRole('alert')).toBeNull()
  stored.mockRestore()
})
