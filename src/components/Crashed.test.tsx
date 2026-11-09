import { act, render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Crashed } from './Crashed'
import { toggleStar } from '@/data/progress'
import { downloadBackup } from '@/lib/backupFile'

vi.mock('@/lib/backupFile', () => ({ downloadBackup: vi.fn() }))

afterEach(() => {
  vi.unstubAllEnvs()
  vi.unstubAllGlobals()
})

test('a crash offers Home as well as Reload, since reloading a crashing address crashes again', () => {
  render(<Crashed error={new Error('boom')} />)
  expect(screen.getByRole('button', { name: 'Reload' })).toBeInTheDocument()
  expect(screen.getByRole('link', { name: 'Go to Home' })).toHaveAttribute('href', '/home')
  // Nothing is lost by leaving, so there's no backup to offer
  expect(screen.getByText(/Your progress is saved on this device\./)).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: 'Download backup' })).toBeNull()
})

test('in the single file Home is an address in the hash, and the page reloads to show it', async () => {
  vi.stubEnv('MODE', 'standalone')
  const reload = vi.fn()
  vi.stubGlobal('location', { ...window.location, reload })
  render(<Crashed error={new Error('boom')} />)
  const home = screen.getByRole('link', { name: 'Go to Home' })
  expect(home).toHaveAttribute('href', '#/home')
  // Changing the hash doesn't reload the page by itself
  await userEvent.setup().click(home)
  await waitFor(() => expect(reload).toHaveBeenCalledOnce())
})

// Last: once a save has failed, this tab stays that way
test('when this browser wasn’t saving progress, the crash page offers a backup before Reload', async () => {
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new DOMException('full', 'QuotaExceededError')
  })
  await act(async () => toggleStar('a'))
  render(<Crashed error={new Error('boom')} />)
  expect(screen.getByText(/progress isn’t saved in this browser/)).toBeInTheDocument()
  expect(screen.queryByText(/Your progress is saved on this device/)).toBeNull()
  expect(screen.getAllByRole('button').map((b) => b.textContent)).toEqual([
    'Download backup',
    'Reload',
  ])
  await userEvent.setup().click(screen.getByRole('button', { name: 'Download backup' }))
  expect(downloadBackup).toHaveBeenCalledOnce()
})
