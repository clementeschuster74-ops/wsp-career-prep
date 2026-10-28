import { renderHook } from '@testing-library/react'
import {
  awardBadges,
  backupText,
  deleteMine,
  deleteSet,
  mockTitle,
  readBackup,
  recordGame,
  recordReveal,
  resetProgress,
  restoreBackup,
  saveMine,
  saveSet,
  setNote,
  toggleInSet,
  toggleStar,
  toggleTag,
  useProgress,
} from './progress'

const current = () => renderHook(() => useProgress()).result.current

beforeEach(() => resetProgress())

test('own questions number on, and deleting one drops its note, star and set entries', async () => {
  const first = await saveMine({
    q: 'Why?',
    a: 'Because.',
    keyPoints: ['one', ' '],
    difficulty: 'easy',
  })
  const second = await saveMine({
    q: 'How?',
    a: '',
    keyPoints: [],
    difficulty: 'hard',
    topic: 'M&A',
  })
  expect([first.number, second.number]).toEqual(['MY-1', 'MY-2'])
  expect(first.keyPoints).toEqual(['one'])
  expect(() => saveMine({ q: ' ', a: '', keyPoints: [], difficulty: 'easy' })).toThrow()
  const set = saveSet({ name: 'Tonight' })
  toggleInSet(set.id, first.id)
  toggleInSet(set.id, 'acc-statements-001')
  setNote(first.id, 'remember the bridge')
  toggleStar(first.id)
  deleteMine(first.id)
  const p = current()
  expect(Object.keys(p.mine)).toEqual([second.id])
  expect(p.notes[first.id]).toBeUndefined()
  expect(p.starred[first.id]).toBeUndefined()
  expect(p.sets[set.id].items).toEqual(['acc-statements-001'])
})

test('a backup restores exactly; a file that is not one changes nothing', async () => {
  await saveMine({ q: 'Why?', a: 'Because.', keyPoints: [], difficulty: 'medium' })
  setNote('acc-statements-001', 'note')
  const backup = backupText()
  expect(readBackup(backup).savedAt).toMatch(/^\d{4}-/)
  resetProgress()
  restoreBackup(backup)
  expect(current().notes).toEqual({ 'acc-statements-001': 'note' })
  expect(current().mine['my-1'].q).toBe('Why?')
  expect(() => restoreBackup('{"kind":"something else"}')).toThrow(/isn’t a backup/)
  expect(() => restoreBackup('not json')).toThrow(/isn’t a backup/)
  expect(current().mine['my-1'].q).toBe('Why?')
})

test('a restored backup with broken parts keeps only what is well formed', () => {
  restoreBackup(
    JSON.stringify({
      kind: 'wsp-interview-prep-progress',
      version: 1,
      progress: {
        starred: 'oops',
        mine: { 'my-3': { id: 'my-3', q: 'Kept', difficulty: 'easy' }, bad: { id: 'bad' } },
        sets: { s: { id: 's', name: '', items: [] } },
      },
    }),
  )
  const p = current()
  expect(p.starred).toEqual({})
  expect(Object.keys(p.mine)).toEqual(['my-3'])
  expect(p.sets).toEqual({})
})

test('a saved mock reads with or without a fixed list, and a malformed list drops the mock', () => {
  const mock = (id: string, extra = {}) => ({
    id,
    role: 'Investment Banking',
    startedAt: 1,
    updatedAt: 1,
    done: true,
    target: 'medium',
    // An older mock: no list, and a difficulty the app no longer offers
    setup: {
      mix: 'full',
      topics: [],
      source: 'all',
      difficulty: 'mixed',
      length: 'interview',
      ...extra,
    },
    rounds: [{ turns: [], answers: [] }],
  })
  restoreBackup(
    JSON.stringify({
      kind: 'wsp-interview-prep-progress',
      version: 1,
      progress: {
        mocks: {
          old: mock('old'),
          listed: mock('listed', { list: { name: 'Valuation drills', numbers: ['VAL-3'] } }),
          bad: mock('bad', { list: { name: 'Valuation drills', numbers: [3] } }),
        },
      },
    }),
  )
  const { mocks } = current()
  expect(Object.keys(mocks).sort()).toEqual(['listed', 'old'])
  expect(mocks.old.setup.list).toBeUndefined()
  expect(mockTitle(mocks.old)).toBe('Full interview · Standard length')
  expect(mocks.listed.setup.list).toEqual({ name: 'Valuation drills', numbers: ['VAL-3'] })
  expect(mockTitle(mocks.listed)).toBe('Valuation drills')
})

test('the activity log: undated actions are logged with their time, capped, backed up and reset', () => {
  const id = 'acc-statements-001'
  const set = saveSet({ name: 'Tonight' })
  toggleStar(id)
  toggleTag(id, 'weak')
  toggleTag(id, 'weak')
  recordReveal(id)
  recordReveal(id) // the same answer again within a minute isn't another read
  setNote(id, 'n')
  toggleInSet(set.id, id)
  deleteSet(set.id)
  const log = current().log
  expect(log.map((e) => e.type)).toEqual([
    'star',
    'weak',
    'untag',
    'reveal',
    'note',
    'set-add',
    'set-delete',
  ])
  expect(log.every((e) => e.at > 0)).toBe(true)
  expect(log[5]).toMatchObject({ id, set: set.id })

  // Restored as saved; a broken entry is dropped
  const backup = JSON.parse(backupText())
  backup.progress.log.push({ at: 'soon', type: 'star', id }, { at: 1, type: 'hack', id })
  resetProgress()
  expect(current().log).toEqual([])
  restoreBackup(JSON.stringify(backup))
  expect(current().log).toEqual(log)

  // Only the last 500 are kept
  for (let i = 0; i < 260; i++) toggleStar(id)
  expect(current().log).toHaveLength(267)
  for (let i = 0; i < 260; i++) toggleStar(id)
  expect(current().log).toHaveLength(500)
  expect(current().log.at(-1)?.type).toBe('star')
  expect(current().log.some((e) => e.type === 'note')).toBe(false) // the oldest went first
})

test('deleting an own question drops its logged actions and logs the deletion', async () => {
  const mine = await saveMine({ q: 'Why?', a: '', keyPoints: [], difficulty: 'easy' })
  toggleStar(mine.id)
  toggleStar('acc-statements-001')
  deleteMine(mine.id)
  expect(current().log.map((e) => [e.type, e.id])).toEqual([
    ['star', 'acc-statements-001'],
    ['mine-delete', mine.id],
  ])
})

test('scores show as bands: Shaky to 6, Almost There to 9, Nailed It at 10', async () => {
  const { bandOf, bandLabel } = await import('./questionMeta')
  expect([undefined, 0, 6, 6.5, 7, 9.9, 10].map(bandOf)).toEqual([
    'none',
    'shaky',
    'shaky',
    'shaky',
    'almost',
    'almost',
    'nailed',
  ])
  expect(bandLabel(8)).toBe('Almost There')
  // Older links with number ranges land on the band that holds most of the range.
  const { readQuestionView } = await import('@/lib/routes')
  expect(readQuestionView(new URLSearchParams('score=5-7')).scores).toEqual(['shaky'])
  expect(readQuestionView(new URLSearchParams('score=8-10')).scores).toEqual(['almost'])
})

test('a day’s first game result stays, and the result and badges clear with a reset', () => {
  recordGame('group-it', '2026-10-07', { solved: false, mistakes: 4 })
  recordGame('group-it', '2026-10-07', { solved: true, mistakes: 0 })
  recordGame('group-it', 'someday', { solved: true, mistakes: 0 })
  expect(Object.keys(current().games)).toEqual(['group-it:2026-10-07'])
  expect(current().games['group-it:2026-10-07']).toMatchObject({ solved: false, mistakes: 4 })
  awardBadges(['first-game'])
  awardBadges(['first-game'])
  expect(Object.keys(current().badges)).toEqual(['first-game'])
  resetProgress()
  expect([current().games, current().badges]).toEqual([{}, {}])
})
