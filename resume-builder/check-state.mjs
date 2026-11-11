// Store checks for typing, saving and moving: node resume-builder/check-state.mjs (synthetic data only).
import assert from 'node:assert/strict'
import { ResumeStore, STORAGE_KEY, findNode, moveDestination } from './app/state.mjs'

const limits = {
  maxResumes: 50,
  maxBackupBytes: 5_000_000,
  maxFieldChars: 2000,
  maxJobTextChars: 20000,
  maxResumeNodes: 2000,
  maxTargetCharacters: 400,
  maxImportSourceBytes: 5_000_000,
  maxRevisions: 20,
  maxNotesPerResume: 200,
  maxNoteChars: 2000,
}
const bullet = (id, text) => ({ id, type: 'bullet', text, level: 0, hidden: false })
const job = (id, bullets) => ({
  id,
  type: 'experience',
  organization: id,
  location: '',
  date: '',
  role: '',
  hidden: false,
  bullets,
})
const resume = {
  schemaVersion: 1,
  id: 'r1',
  title: 'Synthetic',
  kind: 'base',
  baseResumeId: null,
  createdAt: '2026-01-01T00:00:00Z',
  updatedAt: '2026-01-01T00:00:00Z',
  revision: 0,
  source: { kind: 'manual', label: '', needsReview: false },
  target: { role: '', company: '', jobText: '' },
  reviewFlags: [],
  presentation: { preset: 'classic', accent: 'ink' },
  sections: [
    {
      id: 's-contact',
      type: 'personal',
      title: 'Contact',
      hidden: false,
      entries: [
        {
          id: 'p1',
          type: 'personal',
          name: 'A. Candidate',
          address: '',
          phone: '',
          email: '',
          hidden: false,
        },
      ],
    },
    {
      id: 's-work',
      type: 'experience',
      title: 'Experience',
      hidden: false,
      entries: [
        job('j1', [bullet('b1', 'alpha'), bullet('b2', 'bravo')]),
        job('j2', [bullet('b3', 'charlie')]),
      ],
    },
    {
      id: 's-lead',
      type: 'experience',
      title: 'Leadership',
      hidden: false,
      entries: [job('j3', [])],
    },
  ],
}
const memory = () => {
  const items = new Map()
  return {
    full: false,
    getItem: (key) => items.get(key) ?? null,
    setItem(key, value) {
      if (this.full)
        throw Object.assign(new Error('Quota exceeded'), { name: 'QuotaExceededError' })
      items.set(key, value)
    },
  }
}
const locks = { request: (name, options, callback) => Promise.resolve().then(callback) }
const fresh = () => new ResumeStore(resume, resume, memory(), { limits, locks })
const text = (store, id) => findNode(store.current(), id).node.text

// Typing: undo restores the text before the edit session; redo restores the typing.
let store = fresh()
store.beginTextEdit()
for (const value of ['alpha 1', 'alpha 12', 'alpha 123'])
  store.setBulletContent('b1', { text: value }, { textEdit: true })
assert.equal(text(store, 'b1'), 'alpha 123')
assert.ok(store.undo())
assert.equal(text(store, 'b1'), 'alpha')
assert.ok(store.redo())
assert.equal(text(store, 'b1'), 'alpha 123')

// Typing that leaves the resume invalid rolls back the text and the edit checkpoint.
store = fresh()
findNode(store.current(), 'b2').node.level = 7 // An invalid state the keystroke must not commit.
const undoDepth = store.undoStack.length
assert.throws(
  () => store.setBulletContent('b1', { text: 'changed' }, { textEdit: true }),
  /invalid/i,
)
assert.equal(text(store, 'b1'), 'alpha')
assert.equal(store.textCheckpoint, null)
assert.equal(store.undoStack.length, undoDepth)
findNode(store.current(), 'b2').node.level = 0

// Synchronous page-hide save writes the same validated library; a full quota keeps the draft dirty.
store = fresh()
store.setBulletContent('b1', { text: 'saved on hide' }, { textEdit: true })
store.saveNowSync()
assert.equal(store.dirty, false)
assert.match(store.storage.getItem(STORAGE_KEY), /saved on hide/)
store.setBulletContent('b1', { text: 'quota draft' }, { textEdit: true })
store.storage.full = true
assert.throws(() => store.saveNowSync(), /storage for this site is full/i)
assert.equal(store.dirty, true)
assert.equal(text(store, 'b1'), 'quota draft')
store.storage.full = false
await store.saveNow()
assert.match(store.storage.getItem(STORAGE_KEY), /quota draft/)

// Drag never moves a bullet to another job; the explicit action does, as one undoable change at the end.
store = fresh()
assert.equal(moveDestination(store.current(), 'b1', 'j3'), null)
assert.ok(moveDestination(store.current(), 'b1', 'j3', { toJob: true }))
assert.equal(moveDestination(store.current(), 'b1', 's-lead', { toJob: true }), null)
assert.throws(() => store.transferNode('b1', 'j2'), /stay with their item/)
store.transferNode('b1', 'j2', '', 'after', { toJob: true })
assert.deepEqual(
  findNode(store.current(), 'j2').node.bullets.map((node) => node.id),
  ['b3', 'b1'],
)
assert.ok(store.undo())
assert.deepEqual(
  findNode(store.current(), 'j1').node.bullets.map((node) => node.id),
  ['b1', 'b2'],
)

// The contact header stays first.
assert.throws(
  () => store.moveNode('s-lead', 's-contact', 'before'),
  /Contact information stays at the top/,
)
assert.throws(() => store.moveNode('s-contact', 1), /Contact information stays at the top/)
assert.ok(store.moveNode('s-lead', 's-work', 'before'))

// The field the AI quality review judges against: one of four, undoable, Finance when unset.
store = fresh()
assert.throws(() => store.setTarget('field', 'law'), /Unknown resume field/)
store.setTarget('field', 'software')
assert.equal(store.current().target.field, 'software')
assert.ok(store.undo())
assert.equal(store.current().target.field, undefined)

// Parts an import couldn't read: editing the part, "I've fixed it" or deleting the section clears it,
// renaming the section does not, undo brings it back, and the cleared library saves.
const flagged = structuredClone(resume)
flagged.source.unread = ['contact', 's-work', 's-lead'].map((part) => ({
  part,
  reason: 'Two columns ran together.',
}))
store = new ResumeStore(flagged, flagged, memory(), { limits, locks })
const unread = () => (store.current().source.unread || []).map((item) => item.part).join()
store.beginTextEdit()
store.setField('p1', 'name', 'B. Candidate')
store.endTextEdit()
assert.equal(unread(), 's-work,s-lead', 'editing contact clears contact')
assert.ok(store.undo())
assert.equal(unread(), 'contact,s-work,s-lead', 'undo restores the flag')
store.setField('s-work', 'title', 'Work')
assert.equal(unread(), 'contact,s-work,s-lead', 'renaming a section is not fixing it')
store.setBulletContent('b1', { text: 'alpha fixed' })
assert.equal(unread(), 'contact,s-lead', 'editing an entry clears its section')
store.dismissUnread('contact')
assert.equal(unread(), 's-lead')
store.removeNode('s-lead')
assert.equal(store.current().source.unread, undefined, 'deleting the section drops its entry')
await store.saveNow()
assert.equal(JSON.parse(store.storage.getItem(STORAGE_KEY)).resumes[0].source.unread, undefined)
console.log('check-state: ok')
