import { listedFirm } from './firms'

const KEY = 'applications'
const load = () => import('./applications')
const draft = {
  firm: 'Goldman Sachs',
  role: '2028 Summer Analyst',
  stage: 'applied' as const,
  applied: '2026-10-01',
  next: null,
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
          stage: 'hired',
          applied: '2026-02-30',
          next: 'soon',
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
      role: '',
      stage: 'not-applied',
      applied: null,
      next: null,
      link: '',
      notes: '',
      updated: 0,
    },
  ])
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
  saveApplication({ ...added, stage: 'interview', next: '2026-11-03' }, 20)
  expect(currentApplications()).toEqual([
    { ...added, stage: 'interview', next: '2026-11-03', updated: 20 },
  ])
  expect(saveApplication({ ...draft, link: 'javascript:alert(1)' })).toBeNull()
  expect(saveApplication({ ...draft, firm: ' ' })).toBeNull()
  expect(currentApplications()).toHaveLength(1)
  removeApplication(added.id)
  expect(currentApplications()).toEqual([])
  expect(JSON.parse(localStorage.getItem(KEY)!)).toEqual({ v: 1, items: [] })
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

test('firm names match the list whatever their case, spacing or punctuation', () => {
  expect(listedFirm('JP Morgan')).toEqual({ group: 'bulge-bracket', name: 'J.P. Morgan' })
  expect(listedFirm('moelis and company')?.name).toBe('Moelis & Company')
  expect(listedFirm('societe generale')?.name).toBe('Société Générale')
  expect(listedFirm('Blackstone')).toBeNull()
})
