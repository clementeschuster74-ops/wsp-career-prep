import { renderHook } from '@testing-library/react'
import {
  backupText,
  deleteMine,
  readBackup,
  resetProgress,
  restoreBackup,
  saveMine,
  saveSet,
  setNote,
  toggleInSet,
  toggleStar,
  useProgress,
} from './progress'

const current = () => renderHook(() => useProgress()).result.current

beforeEach(() => resetProgress())

test('own questions number on, and deleting one drops its note, star and set entries', () => {
  const first = saveMine({ q: 'Why?', a: 'Because.', keyPoints: ['one', ' '], difficulty: 'easy' })
  const second = saveMine({ q: 'How?', a: '', keyPoints: [], difficulty: 'hard', topic: 'M&A' })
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

test('a backup restores exactly; a file that is not one changes nothing', () => {
  saveMine({ q: 'Why?', a: 'Because.', keyPoints: [], difficulty: 'medium' })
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
