import userEvent from '@testing-library/user-event'
import { act, cleanup, render, screen } from '@testing-library/react'

const KEY = 'question-progress'

beforeEach(() => {
  vi.resetModules()
  vi.restoreAllMocks()
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  URL.createObjectURL = vi.fn(() => 'blob:file')
  URL.revokeObjectURL = vi.fn()
})
afterEach(cleanup)

// The file a click saved: its name and text.
function saving() {
  const files: { name: string; blob: Blob }[] = []
  vi.mocked(URL.createObjectURL).mockImplementation((blob) => {
    files.push({ name: '', blob: blob as Blob })
    return 'blob:file'
  })
  vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(function (
    this: HTMLAnchorElement,
  ) {
    files.at(-1)!.name = this.download
  })
  return files
}

test('nothing shows while saving works', async () => {
  const { SaveNotice } = await import('./SaveNotice')
  const { container } = render(<SaveNotice />)
  expect(container).toBeEmptyDOMElement()
})

test('a failed write shows a lasting alert with a backup to download, gone once a write works', async () => {
  const p = await import('@/data/progress')
  const { SaveNotice } = await import('./SaveNotice')
  const files = saving()
  render(<SaveNotice />)
  const write = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new DOMException('full', 'QuotaExceededError')
  })
  act(() => p.toggleStar('kept'))
  const alert = screen.getByRole('alert')
  expect(alert).toHaveTextContent(
    'Your latest changes aren’t saved in this browser. Its storage is full or blocked. Download a backup to keep them.',
  )
  await userEvent.setup().click(screen.getByRole('button', { name: 'Download backup' }))
  expect(files[0].name).toMatch(/^wall-street-prep-interview-progress-\d{4}-\d{2}-\d{2}\.json$/)
  expect(JSON.parse(await files[0].blob.text()).progress.starred).toEqual({ kept: true })
  write.mockRestore()
  act(() => p.toggleStar('again'))
  expect(screen.queryByRole('alert')).not.toBeInTheDocument()
})

test('the failed-save alert can be hidden, and comes back with the next failure', async () => {
  const p = await import('@/data/progress')
  const { SaveNotice } = await import('./SaveNotice')
  render(<SaveNotice />)
  const full = () =>
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new DOMException('full', 'QuotaExceededError')
    })
  let write = full()
  act(() => p.toggleStar('one'))
  await userEvent.setup().click(screen.getByRole('button', { name: 'Hide' }))
  expect(screen.queryByRole('alert')).not.toBeInTheDocument()
  act(() => p.toggleStar('two'))
  expect(screen.queryByRole('alert')).not.toBeInTheDocument()
  write.mockRestore()
  act(() => p.toggleStar('three'))
  write = full()
  act(() => p.toggleStar('four'))
  expect(screen.getByRole('alert')).toBeInTheDocument()
  write.mockRestore()
})

test('unreadable saved progress is reported; its copy downloads, then is discarded', async () => {
  localStorage.setItem(KEY, '{not json')
  const p = await import('@/data/progress')
  const { SaveNotice } = await import('./SaveNotice')
  const files = saving()
  render(<SaveNotice />)
  expect(screen.getByRole('alert')).toHaveTextContent(
    'Saved progress in this browser couldn’t be read, so this is a fresh start. A copy of the unreadable data was kept.',
  )
  await userEvent.setup().click(screen.getByRole('button', { name: 'Download the copy' }))
  expect(await files[0].blob.text()).toBe('{not json')
  expect(files[0].name).toMatch(/\.txt$/)
  expect(p.unreadableCopy()).toBeNull()
  expect(screen.queryByRole('alert')).not.toBeInTheDocument()
})

test('Dismiss hides the unreadable notice for this visit, keeping the copy', async () => {
  localStorage.setItem(KEY, '{not json')
  const p = await import('@/data/progress')
  const { SaveNotice } = await import('./SaveNotice')
  render(<SaveNotice />)
  await userEvent.setup().click(screen.getByRole('button', { name: 'Dismiss' }))
  expect(screen.queryByRole('alert')).not.toBeInTheDocument()
  expect(p.unreadableCopy()).toBe('{not json')
  cleanup()
  render(<SaveNotice />)
  expect(screen.queryByRole('alert')).not.toBeInTheDocument()
})
