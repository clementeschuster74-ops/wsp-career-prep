import { backupText, readBackup, toggleStar } from '@/data/progress'
import { downloadBackup, restoreStores } from './backupFile'

// jsdom has neither of these (the test stands them in), so what's there is put back after it
const { createObjectURL, revokeObjectURL } = URL
afterEach(() => {
  vi.useRealTimers()
  Object.assign(URL, { createObjectURL, revokeObjectURL })
})

test('the backup downloads as a JSON file named for the local day, then its address is freed', async () => {
  vi.useFakeTimers({ toFake: ['setTimeout', 'Date'] })
  // Late evening: the file takes this day's name wherever the clock is, not the next UTC day's
  vi.setSystemTime(new Date(2026, 10, 8, 23, 30))
  toggleStar('acc-statements-001')
  const create = vi.fn(() => 'blob:backup')
  const revoke = vi.fn()
  Object.assign(URL, { createObjectURL: create, revokeObjectURL: revoke })
  const clicked: { name: string; attached: boolean }[] = []
  vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(function (
    this: HTMLAnchorElement,
  ) {
    clicked.push({ name: this.download, attached: document.body.contains(this) })
  })

  downloadBackup()

  // Attached while clicked, and gone after
  expect(clicked).toEqual([
    { name: 'wall-street-prep-interview-progress-2026-11-08.json', attached: true },
  ])
  expect(document.querySelector('a[download]')).toBeNull()
  const [blob] = create.mock.calls[0] as unknown as [Blob]
  expect(blob.type).toBe('application/json')
  expect(JSON.parse(await blob.text())).toMatchObject({
    kind: 'wsp-interview-prep-progress',
    progress: { starred: { 'acc-statements-001': true } },
  })
  expect(revoke).not.toHaveBeenCalled()
  vi.advanceTimersByTime(1000)
  expect(revoke).toHaveBeenCalledWith('blob:backup')
})

test('the other saved settings travel in the backup and come back with it', async () => {
  toggleStar('acc-statements-001')
  localStorage.setItem('goals', '{"weeklyGoal":9}')
  localStorage.setItem('role', 'Investment Banking')
  localStorage.setItem('unrelated', 'kept out')
  const create = vi.fn(() => 'blob:b')
  Object.assign(URL, { createObjectURL: create, revokeObjectURL: vi.fn() })
  vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {})
  downloadBackup()
  const [blob] = create.mock.calls[0] as unknown as [Blob]
  const { stores } = JSON.parse(await blob.text())
  expect(stores).toMatchObject({ goals: '{"weeklyGoal":9}', role: 'Investment Banking' })
  expect(stores).not.toHaveProperty('unrelated')

  const file = readBackup(
    backupText({ goals: '{"weeklyGoal":9}', role: 'Investment Banking', applications: '[]' }),
  )
  expect(file.stores).toEqual({
    goals: '{"weeklyGoal":9}',
    role: 'Investment Banking',
    applications: '[]',
  })
  // A file made before this had no stores: nothing to put back, so nothing is touched
  expect(readBackup(backupText()).stores).toBeUndefined()

  localStorage.setItem('learner', 'old')
  expect(restoreStores({ goals: '{"weeklyGoal":3}', unrelated: 'x' })).toBe(true)
  expect(localStorage.getItem('goals')).toBe('{"weeklyGoal":3}')
  // Empty when the backup was made: cleared. Keys it doesn't own are never written.
  expect(localStorage.getItem('role')).toBeNull()
  expect(localStorage.getItem('learner')).toBeNull()
  expect(localStorage.getItem('unrelated')).toBe('kept out')
})
