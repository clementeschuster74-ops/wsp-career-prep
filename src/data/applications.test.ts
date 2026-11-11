import { listedFirm } from './firms'

const KEY = 'applications'
const load = () => import('./applications')
const draft = {
  firm: 'Goldman Sachs',
  program: 'sa-2028' as const,
  role: 'Investment Banking Summer Analyst',
  stage: 'applied' as const,
  opens: '2026-09-15',
  closes: null,
  lastYear: null,
  applied: '2026-10-01',
  latest: '',
  locations: 'New York',
  coverLetter: '' as const,
  link: '',
  notes: '',
}

beforeEach(() => vi.resetModules())

test('a damaged entry is dropped or repaired without costing the others', async () => {
  localStorage.setItem(
    KEY,
    JSON.stringify({
      v: 1,
      items: [
        { ...draft, id: 'good', updated: 5 },
        { ...draft, id: 'good', firm: 'Duplicate id' },
        { ...draft, id: 'no-firm', firm: '  ' },
        { ...draft, id: 'bad id!' },
        null,
        {
          id: 'repaired',
          firm: '  Evercore  ',
          program: 'sa-2099',
          stage: 'hired',
          applied: '2026-02-30',
          closes: 'soon',
          coverLetter: 'maybe',
          link: 'javascript:alert(1)',
          notes: 7,
          updated: Infinity,
        },
      ],
    }),
  )
  const { currentApplications } = await load()
  expect(currentApplications()).toEqual([
    { ...draft, id: 'good', updated: 5 },
    {
      id: 'repaired',
      firm: 'Evercore',
      program: 'sa-2027',
      role: '',
      stage: 'not-applied',
      opens: null,
      closes: null,
      lastYear: null,
      applied: null,
      latest: '',
      locations: '',
      coverLetter: '',
      link: '',
      notes: '',
      updated: 0,
    },
  ])
})

test('a first-version entry goes under the first program and keeps its next date in its notes', async () => {
  localStorage.setItem(
    KEY,
    JSON.stringify({
      v: 1,
      items: [{ id: 'old', firm: 'Lazard', stage: 'interview', next: '2026-11-03', notes: 'Call' }],
    }),
  )
  const { currentApplications } = await load()
  expect(currentApplications()[0]).toMatchObject({
    program: 'sa-2027',
    stage: 'interview',
    notes: 'Call\nNext date: 2026-11-03',
  })
})

test('open status follows the dates the student has', async () => {
  const { openStatus } = await load()
  const today = '2026-10-24'
  expect(openStatus({ opens: '2026-10-01', closes: '2026-11-01' }, today)).toBe('open')
  expect(openStatus({ opens: '2026-10-24', closes: '2026-10-24' }, today)).toBe('open')
  expect(openStatus({ opens: '2026-11-01', closes: null }, today)).toBe('upcoming')
  expect(openStatus({ opens: '2026-09-01', closes: '2026-10-23' }, today)).toBe('closed')
  expect(openStatus({ opens: null, closes: '2026-11-01' }, today)).toBe('unknown')
  expect(openStatus({ opens: null, closes: null }, today)).toBe('unknown')
})

test('recently opened is open, and opened within the last week', async () => {
  const { recentlyOpened } = await load()
  const today = '2026-10-24'
  expect(recentlyOpened({ opens: '2026-10-24', closes: null }, today)).toBe(true)
  expect(recentlyOpened({ opens: '2026-10-18', closes: null }, today)).toBe(true)
  expect(recentlyOpened({ opens: '2026-10-17', closes: null }, today)).toBe(false)
  expect(recentlyOpened({ opens: '2026-10-20', closes: '2026-10-22' }, today)).toBe(false)
  expect(recentlyOpened({ opens: '2026-10-30', closes: null }, today)).toBe(false)
})

test('text that is not JSON is set aside, not written over', async () => {
  localStorage.setItem(KEY, '{not json')
  const { currentApplications, saveApplication } = await load()
  expect(currentApplications()).toEqual([])
  saveApplication(draft)
  expect(localStorage.getItem(`${KEY}-unreadable`)).toBe('{not json')
  expect(JSON.parse(localStorage.getItem(KEY)!).items).toHaveLength(1)
})

test('saving adds, edits by id and removes; a bad link or no firm saves nothing', async () => {
  const { saveApplication, removeApplication, currentApplications } = await load()
  const added = saveApplication({ ...draft, link: 'goldmansachs.com/careers' }, 10)!
  expect(added.link).toBe('https://goldmansachs.com/careers')
  saveApplication({ ...added, stage: 'interview', closes: '2026-11-03' }, 20)
  expect(currentApplications()).toEqual([
    { ...added, stage: 'interview', closes: '2026-11-03', updated: 20 },
  ])
  expect(saveApplication({ ...draft, link: 'javascript:alert(1)' })).toBeNull()
  expect(saveApplication({ ...draft, firm: ' ' })).toBeNull()
  expect(currentApplications()).toHaveLength(1)
  removeApplication(added.id)
  expect(currentApplications()).toEqual([])
  expect(JSON.parse(localStorage.getItem(KEY)!)).toEqual({ v: 2, items: [] })
})

test("a change starts from what's saved, so another tab's entries stay", async () => {
  const { saveApplication, currentApplications } = await load()
  saveApplication(draft)
  // Another tab adds one: this tab's copy hasn't seen it yet.
  const saved = JSON.parse(localStorage.getItem(KEY)!)
  saved.items.push({ ...draft, id: 'other-tab', firm: 'Lazard', updated: 1 })
  localStorage.setItem(KEY, JSON.stringify(saved))
  saveApplication({ ...draft, firm: 'Evercore' })
  expect(currentApplications().map((a) => a.firm)).toEqual(['Goldman Sachs', 'Lazard', 'Evercore'])
})

test("after a failed save the next change keeps the one that wasn't saved, and says so", async () => {
  localStorage.removeItem(KEY)
  const { saveApplication, currentApplications, applicationsSaved } = await load()
  const setItem = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new Error('QuotaExceededError')
  })
  saveApplication(draft)
  expect(applicationsSaved()).toBe(false)
  setItem.mockRestore()
  saveApplication({ ...draft, firm: 'Evercore' })
  expect(applicationsSaved()).toBe(true)
  expect(currentApplications().map((a) => a.firm)).toEqual(['Goldman Sachs', 'Evercore'])
  expect(JSON.parse(localStorage.getItem(KEY)!).items).toHaveLength(2)
})

test("another tab's save keeps this tab's change that wasn't saved; a removed entry stays removed", async () => {
  localStorage.removeItem(KEY)
  const { saveApplication, removeApplication, currentApplications, applicationsSaved } =
    await load()
  const gone = saveApplication({ ...draft, firm: 'Evercore' })!
  // Saved before the failure; the other tab deletes it, and this tab doesn't touch it.
  saveApplication({ ...draft, firm: 'Moelis' })
  const setItem = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new Error('QuotaExceededError')
  })
  saveApplication(draft)
  removeApplication(gone.id)
  expect(applicationsSaved()).toBe(false)
  setItem.mockRestore()
  // Another tab saves a list that still has the removed entry, plus one of its own, and without
  // the one it deleted. This tab's unsaved new entry is kept; the deleted one stays deleted.
  const other = { ...draft, id: 'other-tab', firm: 'Lazard', updated: 1 }
  localStorage.setItem(KEY, JSON.stringify({ v: 2, items: [gone, other] }))
  window.dispatchEvent(new StorageEvent('storage', { key: KEY }))
  expect(applicationsSaved()).toBe(true)
  expect(currentApplications().map((a) => a.firm)).toEqual(['Lazard', 'Goldman Sachs'])
  const onDisk = JSON.parse(localStorage.getItem(KEY)!).items as { firm: string }[]
  expect(onDisk.map((a) => a.firm)).toEqual(['Lazard', 'Goldman Sachs'])
})

test('a star is kept when on; old entries load without one and a malformed one is dropped, not the entry', async () => {
  localStorage.setItem(
    KEY,
    JSON.stringify({
      v: 2,
      items: [
        { ...draft, id: 'old', updated: 5 },
        { ...draft, id: 'on', starred: true },
        { ...draft, id: 'off', starred: false },
        { ...draft, id: 'text', starred: 'yes' },
      ],
    }),
  )
  const { currentApplications, saveApplication } = await load()
  const [old, on, off, text] = currentApplications()
  // Nothing about an old entry changes, not even a key
  expect(old).toEqual({ ...draft, id: 'old', updated: 5 })
  expect(Object.keys(old)).not.toContain('starred')
  expect(on.starred).toBe(true)
  expect([off.firm, text.firm]).toEqual(['Goldman Sachs', 'Goldman Sachs'])
  expect([off, text].map((a) => 'starred' in a)).toEqual([false, false])
  // It round-trips through what's saved
  saveApplication({ ...on, notes: 'Called' })
  expect(JSON.parse(localStorage.getItem(KEY)!).items[1]).toMatchObject({
    id: 'on',
    starred: true,
    notes: 'Called',
  })
})

test('starring makes the entry when there is none, and a second toggle unstars it', async () => {
  const { toggleStar, saveApplication, currentApplications } = await load()
  const made = toggleStar('Lazard', 'sa-2028')!
  expect(made).toMatchObject({
    firm: 'Lazard',
    program: 'sa-2028',
    stage: 'not-applied',
    starred: true,
  })
  expect(JSON.parse(localStorage.getItem(KEY)!).items).toEqual([made])
  // The same firm, however it is spelled, is the same entry; another program is another
  toggleStar('lazard', 'sa-2027')
  expect(currentApplications().map((a) => [a.program, a.starred])).toEqual([
    ['sa-2028', true],
    ['sa-2027', true],
  ])
  toggleStar('LAZARD', 'sa-2028')
  expect(currentApplications().map((a) => [a.id === made.id, 'starred' in a])).toEqual([
    [true, false],
    [false, true],
  ])
  // Starring again keeps what the student wrote
  saveApplication({ ...currentApplications()[0], notes: 'Hi' })
  expect(toggleStar('Lazard', 'sa-2028')).toMatchObject({ id: made.id, notes: 'Hi', starred: true })
})

test('firm names match the list whatever their case, spacing or punctuation', () => {
  expect(listedFirm('JP Morgan')).toEqual({ group: 'bulge-bracket', name: 'J.P. Morgan' })
  expect(listedFirm('moelis and company')?.name).toBe('Moelis & Company')
  expect(listedFirm('societe generale')?.name).toBe('Société Générale')
  expect(listedFirm('Blackstone')).toBeNull()
})
