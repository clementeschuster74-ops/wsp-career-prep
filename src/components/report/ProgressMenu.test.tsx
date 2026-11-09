import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { currentProgress, MAX_BACKUP } from '@/data/progress'
import { ProgressMenu } from './ProgressMenu'

const file = (progress: object, stores?: object) =>
  JSON.stringify({ kind: 'wsp-interview-prep-progress', version: 1, progress, stores })

const upload = async (text: string) => {
  const user = userEvent.setup()
  render(<ProgressMenu />)
  await user.upload(
    screen.getByLabelText('Backup file'),
    new File([text], 'backup.json', { type: 'application/json' }),
  )
  return user
}

test('restoring a backup brings back its other settings and reloads the page', async () => {
  const reload = vi.fn()
  vi.spyOn(window, 'location', 'get').mockReturnValue({ ...window.location, reload })
  const text = file({ starred: { a: true } }, { goals: '{"weeklyGoal":9}' })
  const user = await upload(text)
  expect(
    await screen.findByText(/Your Applications, goals, role and name are replaced too/),
  ).toBeVisible()
  await user.click(screen.getByRole('button', { name: 'Restore' }))
  await waitFor(() => expect(reload).toHaveBeenCalled())
  expect(localStorage.getItem('goals')).toBe('{"weeklyGoal":9}')
  expect(currentProgress().starred.a).toBe(true)
})

test('a backup without other settings restores progress and leaves the page alone', async () => {
  const reload = vi.fn()
  vi.spyOn(window, 'location', 'get').mockReturnValue({ ...window.location, reload })
  localStorage.setItem('goals', 'mine')
  const text = file({ starred: { b: true } })
  const user = await upload(text)
  await user.click(await screen.findByRole('button', { name: 'Restore' }))
  await waitFor(() => expect(currentProgress().starred.b).toBe(true))
  expect(reload).not.toHaveBeenCalled()
  expect(localStorage.getItem('goals')).toBe('mine')
})

test('settings the browser won’t save are reported, and the page stays as it is', async () => {
  const reload = vi.fn()
  vi.spyOn(window, 'location', 'get').mockReturnValue({ ...window.location, reload })
  const setItem = Storage.prototype.setItem
  const refuse = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(function (
    this: Storage,
    key: string,
    value: string,
  ) {
    if (key === 'goals') throw new DOMException('Full', 'QuotaExceededError')
    setItem.call(this, key, value)
  })
  const user = await upload(file({ starred: { c: true } }, { goals: '{"weeklyGoal":9}' }))
  await user.click(await screen.findByRole('button', { name: 'Restore' }))
  expect(
    await screen.findByText(/wouldn’t save your Applications, goals, role and name/),
  ).toBeVisible()
  expect(reload).not.toHaveBeenCalled()
  expect(currentProgress().starred.c).toBe(true)
  refuse.mockRestore()
})

// A backup file as the picker hands it over; `size` stands in for a file too big to build here
const backupFile = (text: string, size?: number) => {
  const f = new File([text], 'backup.json', { type: 'application/json' })
  if (size !== undefined) Object.defineProperty(f, 'size', { value: size })
  return f
}
const choose = (f: File) => {
  render(<ProgressMenu />)
  return userEvent.setup().upload(screen.getByLabelText('Backup file'), f)
}

test('a file over three times what a backup can be is refused unread; one of exactly that size is read', async () => {
  const big = backupFile('{}', 3 * MAX_BACKUP + 1)
  const read = vi.spyOn(big, 'text')
  await choose(big)
  const refused = await screen.findByRole('dialog', { name: 'Couldn’t restore' })
  expect(refused).toHaveTextContent('This file is too large to be a backup.')
  expect(refused).toHaveTextContent('Choose a file saved with Download backup.')
  expect(read).not.toHaveBeenCalled()
  await userEvent.setup().click(within(refused).getByRole('button', { name: 'OK' }))

  const exact = backupFile(file({ starred: { d: true } }), 3 * MAX_BACKUP)
  const readExact = vi.spyOn(exact, 'text')
  await userEvent.setup().upload(screen.getByLabelText('Backup file'), exact)
  expect(await screen.findByRole('dialog', { name: 'Restore this backup?' })).toBeVisible()
  expect(readExact).toHaveBeenCalledOnce()
})

test('the chosen file is parsed once, when it is chosen; confirming restores what that read found', async () => {
  const text = file({ starred: { e: true } })
  const user = userEvent.setup()
  render(<ProgressMenu />)
  const parse = vi.spyOn(JSON, 'parse')
  const chosen = backupFile(text)
  const read = vi.spyOn(chosen, 'text')
  await user.upload(screen.getByLabelText('Backup file'), chosen)
  await user.click(await screen.findByRole('button', { name: 'Restore' }))
  await waitFor(() => expect(currentProgress().starred.e).toBe(true))
  expect(read).toHaveBeenCalledOnce()
  expect(parse.mock.calls.filter(([s]) => s === text)).toHaveLength(1)
})

test('a file that is not a backup, or holds nothing, says so and changes nothing', async () => {
  const user = userEvent.setup()
  render(<ProgressMenu />)
  for (const [text, message] of [
    ['{"hello":1}', 'isn’t a backup from Wall Street Prep Interview Prep'],
    [file({}), 'This backup has no progress in it.'],
  ]) {
    await user.upload(screen.getByLabelText('Backup file'), backupFile(text))
    const ask = await screen.findByRole('dialog', { name: 'Couldn’t restore' })
    expect(ask).toHaveTextContent(message)
    expect(ask).toHaveTextContent('Choose a file saved with Download backup.')
    await user.click(within(ask).getByRole('button', { name: 'OK' }))
    expect(screen.queryByRole('dialog')).toBeNull()
  }
})
