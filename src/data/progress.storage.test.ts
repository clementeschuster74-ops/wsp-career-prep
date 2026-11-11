import { act, renderHook } from '@testing-library/react'
import type { Progress } from './progress'

afterEach(() => Object.defineProperty(navigator, 'locks', { configurable: true, value: undefined }))

const KEY = 'question-progress'
const backup = (progress: unknown) =>
  JSON.stringify({ kind: 'wsp-interview-prep-progress', version: 1, progress })
const empty = (): Progress => ({
  starred: {},
  tags: {},
  drills: {},
  focus: {},
  sessions: {},
  conversations: {},
  mocks: {},
  notes: {},
  mine: {},
  sets: {},
  log: [],
  badges: {},
  games: {},
})

beforeEach(() => {
  vi.resetModules()
  vi.restoreAllMocks()
})

test('legacy learner data survives version migration and unknown metadata', async () => {
  const raw = {
    ...empty(),
    starred: { a: true },
    tags: { a: 'weak' },
    notes: { a: 'remember' },
    future: { ignored: true },
  }
  localStorage.setItem(KEY, JSON.stringify(raw))
  const p = await import('./progress')
  expect(p.currentProgress()).toEqual({
    ...empty(),
    starred: { a: true },
    tags: { a: 'weak' },
    notes: { a: 'remember' },
  })
  p.toggleStar('b')
  expect(JSON.parse(localStorage.getItem(KEY)!).v).toBe(2)
  expect(p.currentProgress().starred).toEqual({ a: true, b: true })
  expect(JSON.parse(p.backupText()).progress).not.toHaveProperty('_sync')
})

test('nested corruption is discarded without discarding unrelated valid records', async () => {
  const p = await import('./progress')
  p.restoreBackup(
    backup({
      ...empty(),
      starred: { good: true, bad: 'yes' },
      tags: { good: 'weak', bad: 'green' },
      focus: { good: 1, bad: null },
      drills: {
        good: { at: 1, verdict: 'ready', attempts: [{ at: 1, verdict: 'ready', points: ['hit'] }] },
        bad: { at: 2, verdict: 'ready', attempts: [{ points: 'oops' }] },
      },
      sessions: { lesson: { good: { at: 1, status: 'shaky' }, bad: { status: 'oops' } } },
      conversations: { bad: { messages: null } },
      mocks: { bad: { rounds: [null] } },
      plan: { weeks: [null] },
      placement: { items: [null] },
    }),
  )
  expect(p.currentProgress()).toMatchObject({
    starred: { good: true },
    tags: { good: 'weak' },
    focus: { good: 1 },
    sessions: { lesson: { good: { at: 1, status: 'shaky' } } },
    conversations: {},
    mocks: {},
  })
  expect(Object.keys(p.currentProgress().drills)).toEqual(['good'])
  expect(p.currentProgress().plan).toBeUndefined()
  expect(p.currentProgress().placement).toBeUndefined()
})

test('an attempt keeps how the answer was built; earlier attempts without it stay valid; a bad value is dropped', async () => {
  const p = await import('./progress')
  p.recordDrill('q', { verdict: 'almost', points: ['hit', 'hit'], delivery: 'fail' })
  expect(p.currentProgress().drills.q.attempts?.[0].delivery).toBe('fail')
  // All key points with a delivery fail reads as 9 (Almost There), not 10
  expect(p.lastScore(p.currentProgress().drills.q)).toBe(9)
  p.restoreBackup(
    backup({
      ...empty(),
      drills: {
        old: { at: 1, verdict: 'ready', attempts: [{ at: 1, verdict: 'ready', points: ['hit'] }] },
        built: {
          at: 1,
          verdict: 'ready',
          attempts: [{ at: 1, verdict: 'ready', points: ['hit'], delivery: 'pass' }],
        },
        garbage: {
          at: 1,
          verdict: 'ready',
          attempts: [{ at: 1, verdict: 'ready', points: ['hit'], delivery: 'maybe' }],
        },
      },
    }),
  )
  expect(Object.keys(p.currentProgress().drills).sort()).toEqual(['built', 'old'])
  expect(p.lastScore(p.currentProgress().drills.old)).toBe(10)
})

test('blocked and quota-limited storage retains memory and warns without saved text', async () => {
  const p = await import('./progress')
  const warn = vi.spyOn(console, 'warn').mockImplementation(() => {})
  vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new DOMException('quota secret detail', 'QuotaExceededError')
  })
  p.setNote('a', 'private learner text')
  p.toggleStar('b')
  expect(p.currentProgress().notes.a).toBe('private learner text')
  expect(p.currentProgress().starred.b).toBe(true)
  expect(warn).toHaveBeenCalledTimes(1)
  expect(JSON.stringify(warn.mock.calls)).not.toMatch(/private learner text|secret detail/)
})

test('random JSON never makes validated learner state unsafe to traverse', async () => {
  const p = await import('./progress')
  let seed = 571
  const random = () => (seed = (seed * 1664525 + 1013904223) >>> 0) / 2 ** 32
  const junk = (depth = 0): unknown => {
    const values: unknown[] = [null, false, 42, 'bad', []]
    if (depth < 2)
      values.push({ at: junk(depth + 1), rounds: [junk(depth + 1)], points: junk(depth + 1) })
    return values[Math.floor(random() * values.length)]
  }
  for (let i = 0; i < 100; i++) {
    const raw = Object.fromEntries(Object.keys(empty()).map((k) => [k, { broken: junk() }]))
    expect(() => p.restoreBackup(backup(raw))).not.toThrow()
    for (const d of Object.values(p.currentProgress().drills))
      expect(Array.isArray(d.attempts ?? [])).toBe(true)
    for (const c of Object.values(p.currentProgress().conversations))
      expect(Array.isArray(c.messages)).toBe(true)
  }
})

function locks() {
  let tail = Promise.resolve()
  const request = vi.fn((_name: string, work: () => unknown) => {
    const next = tail.then(work)
    tail = next.then(() => undefined)
    return next
  })
  Object.defineProperty(navigator, 'locks', { configurable: true, value: { request } })
  return {
    settle: async () => {
      for (let i = 0; i < 20; i++) await Promise.resolve()
      await tail
    },
    remove: () => {
      Object.defineProperty(navigator, 'locks', { configurable: true, value: undefined })
    },
  }
}

test('two tab writes merge distinct stars/tags, same-key ties and all drill attempts', async () => {
  const lock = locks()
  const a = await import('./progress')
  vi.resetModules()
  const b = await import('./progress')
  a.toggleStar('a')
  b.toggleStar('b')
  a.toggleTag('a', 'weak')
  b.toggleTag('b', 'mastered')
  a.setNote('same', 'first')
  b.setNote('same', 'later')
  a.recordDrill('q', { verdict: 'ready', points: ['hit'] }, 'first')
  b.recordDrill('q', { verdict: 'almost', points: ['partial'] }, 'second')
  await lock.settle()
  const saved = JSON.parse(localStorage.getItem(KEY)!)
  expect(saved.starred).toEqual({ a: true, b: true })
  expect(saved.tags).toEqual({ a: 'weak', b: 'mastered' })
  expect(saved.notes.same).toBe('later')
  expect(saved.drills.q.attempts.map((x: { wording: string }) => x.wording)).toEqual([
    'first',
    'second',
  ])
  window.dispatchEvent(
    new StorageEvent('storage', { key: KEY, newValue: localStorage.getItem(KEY) }),
  )
  expect(a.currentProgress()).toEqual(b.currentProgress())
  lock.remove()
})

test('explicit deletes and resets beat stale queued updates', async () => {
  const a = await import('./progress')
  a.setNote('q', 'initial')
  a.toggleStar('q')
  vi.resetModules()
  const b = await import('./progress')
  const lock = locks()
  a.setNote('q', '')
  b.setNote('q', 'stale')
  a.toggleStar('q')
  b.toggleStar('other')
  await lock.settle()
  expect(JSON.parse(localStorage.getItem(KEY)!).notes).toEqual({})
  expect(JSON.parse(localStorage.getItem(KEY)!).starred).toEqual({ other: true })
  a.resetProgress()
  b.setNote('q', 'before reset was observed')
  await lock.settle()
  expect(JSON.parse(localStorage.getItem(KEY)!).notes).toEqual({})
  lock.remove()
})

test('new own questions allocate distinct sequential IDs inside the shared lock', async () => {
  const a = await import('./progress')
  vi.resetModules()
  const b = await import('./progress')
  const lock = locks()
  const first = a.saveMine({ q: 'one', a: 'one', difficulty: 'easy', keyPoints: [] })
  const second = b.saveMine({ q: 'two', a: 'two', difficulty: 'easy', keyPoints: [] })
  expect(a.currentProgress().mine).toEqual({})
  expect((await first).id).toBe('my-1')
  expect((await second).id).toBe('my-2')
  expect(Object.keys(JSON.parse(localStorage.getItem(KEY)!).mine)).toEqual(['my-1', 'my-2'])
  lock.remove()
})

test('random competing writes retain every distinct star/tag and the latest note', async () => {
  const a = await import('./progress')
  vi.resetModules()
  const b = await import('./progress')
  const lock = locks()
  let seed = 628
  const want: Record<string, true> = {},
    tags: Record<string, 'mastered' | 'weak'> = {}
  for (let i = 0; i < 80; i++) {
    seed = (seed * 1664525 + 1013904223) >>> 0
    const tab = seed % 2 ? a : b,
      id = `q-${i}`,
      tag = seed % 3 ? 'mastered' : 'weak'
    tab.toggleStar(id)
    tab.toggleTag(id, tag)
    tab.setNote('same', String(i))
    want[id] = true
    tags[id] = tag
  }
  await lock.settle()
  const saved = JSON.parse(localStorage.getItem(KEY)!)
  expect(saved.starred).toEqual(want)
  expect(saved.tags).toEqual(tags)
  expect(saved.notes.same).toBe('79')
  expect(saved.log).toHaveLength(240)
  lock.remove()
})

test('own-question deletion removes concurrent set references and blocks stale notes', async () => {
  const a = await import('./progress')
  const mine = await a.saveMine({ q: 'one', a: 'answer', keyPoints: [], difficulty: 'easy' })
  vi.resetModules()
  const b = await import('./progress')
  const lock = locks()
  b.saveSet({ id: 'set', name: 'Concurrent set', items: [mine.id, 'bank'] })
  a.deleteMine(mine.id)
  b.setNote(mine.id, 'late note')
  await lock.settle()
  const saved = JSON.parse(localStorage.getItem(KEY)!)
  expect(saved.mine).toEqual({})
  expect(saved.notes).toEqual({})
  expect(saved.sets.set.items).toEqual(['bank'])
  lock.remove()
})

test('six-attempt cap appends the newest attempt rather than dropping it at capacity', async () => {
  const p = await import('./progress')
  for (let i = 0; i < 10; i++) p.recordDrill('q', { verdict: 'ready', points: ['hit'] }, String(i))
  expect(p.currentProgress().drills.q.attempts?.map((a) => a.wording)).toEqual([
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
  ])
})

const quotaFull = () =>
  vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new DOMException('full', 'QuotaExceededError')
  })
const disk = () => JSON.parse(localStorage.getItem(KEY)!)

test('after a failed write the next one saves everything since, and says so until then', async () => {
  const p = await import('./progress')
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  const hook = renderHook(() => p.useSaveFailed())
  const write = quotaFull()
  expect(hook.result.current).toBe(false)
  act(() => p.setNote('a', 'while full'))
  expect(hook.result.current).toBe(true)
  act(() => p.toggleStar('a'))
  expect(p.saveFailed()).toBe(true)
  expect(localStorage.getItem(KEY)).toBeNull()
  write.mockRestore()
  act(() => p.toggleStar('b'))
  expect(hook.result.current).toBe(false)
  hook.unmount()
  expect(disk().notes).toEqual({ a: 'while full' })
  expect(disk().starred).toEqual({ a: true, b: true })
  // A reload reads it all back
  vi.resetModules()
  expect((await import('./progress')).currentProgress().starred).toEqual({ a: true, b: true })
})

test('recovery keeps what another tab saved during the failure, and its storage events show here', async () => {
  const p = await import('./progress')
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  const write = quotaFull()
  p.setNote('local', 'kept this visit')
  write.mockRestore()
  const remote = {
    ...empty(),
    notes: { remote: 'durable other tab' },
    v: 2,
    _sync: { revision: 5, reset: 0, deleted: {} },
  }
  localStorage.setItem(KEY, JSON.stringify(remote))
  // Still failing here: the other tab's save shows, with this tab's unsaved note on it
  const again = quotaFull()
  window.dispatchEvent(new StorageEvent('storage', { key: KEY }))
  expect(p.currentProgress().notes).toEqual({
    remote: 'durable other tab',
    local: 'kept this visit',
  })
  again.mockRestore()
  p.toggleStar('local')
  expect(disk().notes).toEqual({ remote: 'durable other tab', local: 'kept this visit' })
  expect(disk().starred).toEqual({ local: true })
  expect(p.saveFailed()).toBe(false)
})

test('a reset and a delete made while writes fail still hold after recovery', async () => {
  const p = await import('./progress')
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  p.setNote('q', 'old')
  p.toggleStar('before')
  const mine = await p.saveMine({ q: 'one', a: 'answer', keyPoints: [], difficulty: 'easy' })
  const stale = p.progressWriteGuard('conversation')
  const write = quotaFull()
  p.resetProgress()
  p.toggleStar('after reset')
  const fresh = p.progressWriteGuard('conversation-new')
  // (A new own question needs a working write; one saved by id is kept to replay like the rest)
  const kept = await p.saveMine({
    id: 'my-5',
    q: 'two',
    a: 'answer',
    keyPoints: [],
    difficulty: 'easy',
  })
  expect(p.currentProgress().mine).toHaveProperty('my-5')
  p.setNote('q', 'gone')
  p.setNote('q', '')
  p.setNote('q', 'replacement')
  p.deleteMine(kept.id)
  write.mockRestore()
  p.toggleStar('recovered')
  const saved = disk()
  expect(saved.starred).toEqual({ 'after reset': true, recovered: true })
  expect(saved.notes).toEqual({ q: 'replacement' })
  expect(saved.mine).toEqual({})
  expect(saved.mine).not.toHaveProperty(mine.id)
  expect(saved._sync.reset).toBeGreaterThan(0)
  expect(saved._sync.deleted).toHaveProperty(`mine:${kept.id}`)
  expect(stale()).toBe(false)
  expect(fresh()).toBe(true)
  // Later work counts as having seen both
  p.setNote('q', 'later')
  p.toggleStar(kept.id)
  expect(disk().notes.q).toBe('later')
  expect(disk().starred[kept.id]).toBe(true)
})

test('with nothing readable on disk and a full storage, this tab keeps going, then saves it all', async () => {
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  localStorage.setItem(KEY, '{not json')
  const p = await import('./progress')
  const write = quotaFull()
  for (let i = 0; i < 30; i++) p.toggleStar(`q-${i}`)
  expect(Object.keys(p.currentProgress().starred)).toHaveLength(30)
  expect(p.saveFailed()).toBe(true)
  write.mockRestore()
  p.toggleStar('last')
  expect(Object.keys(disk().starred)).toHaveLength(31)
  expect(p.saveFailed()).toBe(false)
  // The unreadable text was set aside first
  expect(p.unreadableCopy()).toBe('{not json')
})

test('nothing readable on disk, storage full: work since then survives another tab saving first', async () => {
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  localStorage.setItem(KEY, '{not json')
  const p = await import('./progress')
  const write = quotaFull()
  for (let i = 0; i < 5; i++) p.toggleStar(`q-${i}`)
  write.mockRestore()
  localStorage.setItem(
    KEY,
    JSON.stringify({
      ...empty(),
      starred: { remote: true },
      v: 2,
      _sync: { revision: 1, reset: 0, deleted: {} },
    }),
  )
  p.toggleStar('last')
  const want = ['last', 'q-0', 'q-1', 'q-2', 'q-3', 'q-4', 'remote']
  expect(Object.keys(disk().starred).sort()).toEqual(want)
  expect(Object.keys(p.currentProgress().starred).sort()).toEqual(want)
  expect(p.saveFailed()).toBe(false)
})

test('a new own question exists only once written; with nothing readable on disk it stays in memory', async () => {
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  const p = await import('./progress')
  const write = quotaFull()
  await expect(
    p.saveMine({ q: 'A question', a: 'answer', keyPoints: [], difficulty: 'easy' }),
  ).rejects.toThrow('This question couldn’t be saved: this browser’s storage is full.')
  expect(p.currentProgress().mine).toEqual({})
  expect(p.saveFailed()).toBe(true)
  // Another tab saves its own my-1 meanwhile; nothing of ours lands on it
  write.mockRestore()
  localStorage.setItem(
    KEY,
    JSON.stringify({
      ...empty(),
      mine: {
        'my-1': { id: 'my-1', q: 'B question', a: 'b', keyPoints: [], difficulty: 'easy', at: 1 },
      },
      v: 2,
      _sync: { revision: 3, reset: 0, deleted: {} },
    }),
  )
  p.toggleStar('x')
  expect(p.saveFailed()).toBe(false)
  expect(Object.keys(disk().mine)).toEqual(['my-1'])
  expect(disk().mine['my-1'].q).toBe('B question')
  expect(p.currentProgress().mine['my-1'].q).toBe('B question')

  // Storage blocked and unreadable for every tab: created here as before
  localStorage.setItem(KEY, '{not json')
  vi.resetModules()
  const blocked = await import('./progress')
  const again = quotaFull()
  const mine = await blocked.saveMine({
    q: 'C question',
    a: 'c',
    keyPoints: [],
    difficulty: 'easy',
  })
  expect(blocked.currentProgress().mine[mine.id].q).toBe('C question')
  again.mockRestore()
})

test('a failing visit replays its unsaved changes only when the disk has moved', async () => {
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  const p = await import('./progress')
  const write = quotaFull()
  // An own-question edit reads draft.id each time it is applied: a counter for its replays
  let applied = 0
  const draft = {
    q: 'edited',
    a: 'answer',
    keyPoints: [],
    difficulty: 'easy' as const,
    get id() {
      applied++
      return 'my-1'
    },
  }
  await p.saveMine(draft)
  const once = applied
  for (let i = 0; i < 20; i++) p.toggleStar(`q-${i}`)
  expect(applied).toBe(once)
  // Another tab saved: the next commit replays the list on it once
  write.mockRestore()
  localStorage.setItem(
    KEY,
    JSON.stringify({
      ...empty(),
      starred: { remote: true },
      v: 2,
      _sync: { revision: 4, reset: 0, deleted: {} },
    }),
  )
  const again = quotaFull()
  p.toggleStar('after remote')
  const replayed = applied
  expect(replayed).toBeGreaterThan(once)
  p.toggleStar('one more')
  expect(applied).toBe(replayed)
  again.mockRestore()
  p.toggleStar('saved')
  expect(disk().mine['my-1'].q).toBe('edited')
  expect(Object.keys(disk().starred)).toHaveLength(24)
})

test('a rejected lock request still writes', async () => {
  const p = await import('./progress')
  Object.defineProperty(navigator, 'locks', {
    configurable: true,
    value: { request: () => Promise.reject(new Error('locks disabled')) },
  })
  await new Promise<void>((done) => {
    p.toggleStar('x')
    setTimeout(done)
  })
  expect(disk().starred).toEqual({ x: true })
  expect(p.saveFailed()).toBe(false)
  p.toggleStar('y')
  await Promise.resolve()
  await Promise.resolve()
  expect(disk().starred).toEqual({ x: true, y: true })
})

test('unreadable saved progress is kept once, reported, and can be discarded', async () => {
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  localStorage.setItem(KEY, '{not json')
  const p = await import('./progress')
  expect(p.currentProgress()).toEqual(empty())
  expect(p.unreadableCopy()).toBe('{not json')
  // A second bad read doesn't replace the first copy
  localStorage.setItem(KEY, '{also bad')
  vi.resetModules()
  await import('./progress')
  expect(p.unreadableCopy()).toBe('{not json')
  p.discardUnreadableCopy()
  expect(p.unreadableCopy()).toBeNull()
})

test('a backup file with no progress in it is refused, not restored as a reset', async () => {
  const p = await import('./progress')
  p.toggleStar('kept')
  for (const progress of [undefined, null, [], 'x'])
    expect(() =>
      p.restoreBackup(
        JSON.stringify({ kind: 'wsp-interview-prep-progress', version: 1, progress }),
      ),
    ).toThrow('This file isn’t a backup')
  expect(p.currentProgress().starred).toEqual({ kept: true })
  expect(() => p.restoreBackup(backup({}))).not.toThrow()
})

test('notes of two merged questions are joined whole, read back whole, and an edit keeps them', async () => {
  // acc-advanced-002 was merged into acc-advanced-001.
  const [kept, merged] = ['k'.repeat(1500), 'm'.repeat(900)]
  localStorage.setItem(
    KEY,
    JSON.stringify({ ...empty(), notes: { 'acc-advanced-001': kept, 'acc-advanced-002': merged } }),
  )
  const p = await import('./progress')
  const joined = `${kept}\n\n${merged}`
  expect(p.noteOf('acc-advanced-001')).toBe(joined)
  p.toggleStar('x')
  vi.resetModules()
  const reloaded = await import('./progress')
  expect(reloaded.noteOf('acc-advanced-001')).toBe(joined)
  // Editing it (the field lets the student shorten a long note, not lengthen it) keeps the rest
  reloaded.setNote('acc-advanced-001', joined.slice(1))
  expect(reloaded.noteOf('acc-advanced-001')).toBe(joined.slice(1))
  // What the student types is still capped
  reloaded.setNote('new', 'x'.repeat(3000))
  expect(reloaded.noteOf('new')).toHaveLength(2000)
})

test('practice is counted by day as it happens, merged across tabs, validated and reset', async () => {
  const lock = locks()
  const a = await import('./progress')
  vi.resetModules()
  const b = await import('./progress')
  const today = a.dayKey(Date.now())
  a.recordDrill('q', { verdict: 'ready', points: ['hit'] })
  b.recordDrill('r', { verdict: 'ready', points: ['hit'] })
  // Not scored: not counted
  a.recordDrill('s', { verdict: 'ready' })
  b.recordSessionConcept('lesson', 'concept', 'understood')
  await lock.settle()
  expect(disk().activity).toEqual({ [today]: { answered: 2, concepts: 1 } })
  lock.remove()
  // The tab that saved last has both tabs' practice
  const text = b.backupText()
  a.restoreBackup(
    backup({
      ...empty(),
      activity: {
        '2026-10-01': { answered: 3, concepts: 0 },
        '2026-13-45': { answered: 1, concepts: 0 },
        today: { answered: 1, concepts: 0 },
        '2026-10-02': { answered: -1, concepts: 0 },
        '2026-10-03': { answered: 1.5, concepts: 0 },
        '2026-10-04': { answered: 1 },
      },
    }),
  )
  expect(a.currentProgress().activity).toEqual({ '2026-10-01': { answered: 3, concepts: 0 } })
  a.resetProgress()
  expect(a.currentProgress().activity).toBeUndefined()
  a.restoreBackup(text)
  expect(a.currentProgress().activity).toEqual({ [today]: { answered: 2, concepts: 1 } })
})

test('a concept counts once a day, however often the tutor updates it', async () => {
  const p = await import('./progress')
  const today = p.dayKey(Date.now())
  p.recordSessionConcept('lesson', 'concept', 'shaky')
  p.recordSessionConcept('lesson', 'concept', 'shaky')
  p.recordSessionConcept('lesson', 'concept', 'understood')
  expect(p.currentProgress().activity).toEqual({ [today]: { answered: 0, concepts: 1 } })
  p.recordSessionConcept('lesson', 'other', 'understood')
  expect(p.currentProgress().activity).toEqual({ [today]: { answered: 0, concepts: 2 } })
})

test('a stored mock needs at least one round', async () => {
  const p = await import('./progress')
  const mock = {
    id: 'm',
    role: 'Investment Banking',
    setup: { mix: 'full', topics: [], source: 'all', difficulty: 'standard', length: 'quick' },
    startedAt: 1,
    updatedAt: 1,
    done: true,
    target: 'easy',
    rounds: [],
  }
  p.restoreBackup(backup({ ...empty(), mocks: { m: mock } }))
  expect(p.currentProgress().mocks).toEqual({})
  // An unknown mix or length still has a name
  expect(
    p.mockTitle({ ...mock, setup: { ...mock.setup, mix: 'odd', length: 'constructor' } } as never),
  ).toBe('Full interview · Standard length')
  p.restoreBackup(
    backup({ ...empty(), mocks: { m: { ...mock, rounds: [{ turns: [], answers: [] }] } } }),
  )
  expect(Object.keys(p.currentProgress().mocks)).toEqual(['m'])
})

test('late placement scoring increments apply to the latest saved test across tabs', async () => {
  const a = await import('./progress')
  a.savePlacement(() => ({ role: 'Investment Banking', items: ['q'], startedAt: 1, byRules: 0 }))
  vi.resetModules()
  const b = await import('./progress')
  const lock = locks()
  a.savePlacement((p) => ({ ...p!, byRules: p!.byRules + 1 }))
  b.savePlacement((p) => ({ ...p!, byRules: p!.byRules + 1 }))
  await lock.settle()
  expect(JSON.parse(localStorage.getItem(KEY)!).placement.byRules).toBe(2)
  lock.remove()
})

test('repeating a wording keeps it last, preserving the existing next-drill rotation', async () => {
  const p = await import('./progress')
  for (const wording of ['first', 'second', 'first'])
    p.recordDrill('q', { verdict: 'ready' }, wording)
  expect(p.currentProgress().drills.q.asked).toEqual(['second', 'first'])
})

test('an ignored stale write does not make later queued stale writes newer than a reset/delete', async () => {
  const a = await import('./progress')
  a.setNote('q', 'initial')
  vi.resetModules()
  const b = await import('./progress')
  const lock = locks()
  a.setNote('q', '')
  b.setNote('q', 'stale one')
  b.setNote('q', 'stale two')
  await lock.settle()
  expect(JSON.parse(localStorage.getItem(KEY)!).notes).toEqual({})
  a.resetProgress()
  b.toggleStar('stale one')
  b.toggleStar('stale two')
  await lock.settle()
  expect(JSON.parse(localStorage.getItem(KEY)!).starred).toEqual({})
  lock.remove()
})

test('unrelated optimistic writes and durable publication retain reader reference identity', async () => {
  const p = await import('./progress')
  await p.saveMine({ q: 'one', a: 'answer', keyPoints: [], difficulty: 'easy' })
  p.recordDrill('q', { verdict: 'ready' })
  p.recordSessionConcept('lesson', 'concept', 'understood')
  const before = p.currentProgress()
  const own = p.ownQuestions(before.mine)
  const lock = locks()
  p.setNote('q', 'remember')
  const optimistic = p.currentProgress()
  expect(optimistic.drills).toBe(before.drills)
  expect(optimistic.sessions).toBe(before.sessions)
  expect(optimistic.mine).toBe(before.mine)
  expect(p.ownQuestions(optimistic.mine)).toBe(own)
  await lock.settle()
  expect(p.currentProgress()).toBe(optimistic)
  lock.remove()
})

test('saved plans require a week and readable calendar dates for plan readers', async () => {
  const p = await import('./progress')
  const valid = {
    role: 'Investment Banking',
    interviewDate: '2026-12-01',
    weeklyGoal: 5,
    start: '2026-11-01',
    createdAt: 1,
    by: 'rules',
    summary: 'Practice',
    weeks: [{ focus: 'Accounting', sessions: [], questions: [], mocks: ['final'] }],
  }
  p.restoreBackup(backup({ ...empty(), plan: valid }))
  expect(p.currentProgress().plan).toEqual(valid)
  // A plan saved before mocks were scheduled still loads, with none.
  const old = { ...valid, weeks: [{ focus: 'Accounting', sessions: [], questions: ['ACC-1'] }] }
  p.restoreBackup(backup({ ...empty(), plan: old }))
  expect(p.currentProgress().plan?.weeks).toEqual([{ ...old.weeks[0], mocks: [] }])
  for (const invalid of [
    { weeks: [] },
    { start: 'not a date' },
    { interviewDate: 'bad' },
    { weeks: [{ ...valid.weeks[0], mocks: ['bogus'] }] },
  ]) {
    p.restoreBackup(backup({ ...empty(), plan: { ...valid, ...invalid } }))
    expect(p.currentProgress().plan).toBeUndefined()
  }
})

test('in-flight result guards reject remote resets and deletion before storage events arrive', async () => {
  const a = await import('./progress')
  const mine = await a.saveMine({ q: 'one', a: 'answer', keyPoints: [], difficulty: 'easy' })
  vi.resetModules()
  const b = await import('./progress')
  const deletedResult = b.progressWriteGuard(mine.id)
  const unrelatedResult = b.progressWriteGuard('bank-question')
  const lock = locks()
  a.deleteMine(mine.id)
  await lock.settle()
  if (deletedResult()) b.recordDrill(mine.id, { verdict: 'ready' })
  expect(deletedResult()).toBe(false)
  expect(unrelatedResult()).toBe(true)
  // A stale view starting work before its storage event is delivered is stale too.
  expect(b.progressWriteGuard(mine.id)()).toBe(false)
  const conversationResult = b.progressWriteGuard('conversation')
  a.resetProgress()
  await lock.settle()
  expect(conversationResult()).toBe(false)
  expect(JSON.parse(localStorage.getItem(KEY)!).drills).toEqual({})
  lock.remove()
})

test('local reset invalidates old results while fresh activity survives its queued commit', async () => {
  const p = await import('./progress')
  const old = p.progressWriteGuard('conversation')
  const lock = locks()
  p.resetProgress()
  expect(old()).toBe(false)
  const fresh = p.progressWriteGuard('conversation-new')
  expect(fresh()).toBe(true)
  await lock.settle()
  expect(fresh()).toBe(true)
  p.toggleStar('new activity')
  await lock.settle()
  expect(p.currentProgress().starred).toEqual({ 'new activity': true })
  lock.remove()
})

test('local deletion invalidates a pending result without blocking an unrelated new request', async () => {
  const p = await import('./progress')
  const mine = await p.saveMine({ q: 'one', a: 'answer', keyPoints: [], difficulty: 'easy' })
  const pending = p.progressWriteGuard(mine.id)
  const lock = locks()
  p.deleteMine(mine.id)
  expect(pending()).toBe(false)
  const newRequest = p.progressWriteGuard('bank-question')
  await lock.settle()
  expect(pending()).toBe(false)
  expect(newRequest()).toBe(true)
  lock.remove()
})

test('queued local deletions permit causally later note, tag, set and own-question replacements', async () => {
  const p = await import('./progress')
  p.setNote('q', 'old')
  p.toggleTag('q', 'mastered')
  p.saveSet({ id: 'set', name: 'Old', items: ['q'] })
  const mine = await p.saveMine({ q: 'old', a: 'answer', keyPoints: [], difficulty: 'easy' })
  const lock = locks()
  p.setNote('q', '')
  p.setNote('q', 'replacement')
  p.toggleTag('q', 'mastered')
  p.toggleTag('q', 'weak')
  p.deleteSet('set')
  p.saveSet({ id: 'set', name: 'Replacement', items: ['q'] })
  p.deleteMine(mine.id)
  const saved = p.saveMine({
    id: mine.id,
    q: 'replacement',
    a: 'answer',
    keyPoints: [],
    difficulty: 'easy',
  })
  await lock.settle()
  const durable = JSON.parse(localStorage.getItem(KEY)!)
  expect(durable.notes.q).toBe('replacement')
  expect(durable.tags.q).toBe('weak')
  expect(durable.sets.set.name).toBe('Replacement')
  expect(durable.mine[mine.id]).toEqual(await saved)
  expect(
    durable.log.filter((e: { type: string; id: string }) => e.type === 'note' && e.id === 'q'),
  ).toHaveLength(3)
  lock.remove()
})

test('rejected stale question and set updates do not recreate activity after deletion', async () => {
  const a = await import('./progress')
  const mine = await a.saveMine({ q: 'one', a: 'answer', keyPoints: [], difficulty: 'easy' })
  a.saveSet({ id: 'set', name: 'Study', items: ['bank'] })
  vi.resetModules()
  const b = await import('./progress')
  const lock = locks()
  a.deleteMine(mine.id)
  a.deleteSet('set')
  b.setNote(mine.id, 'late')
  b.toggleStar(mine.id)
  b.toggleTag(mine.id, 'weak')
  b.recordReveal(mine.id)
  b.toggleInSet('set', 'another-bank')
  await lock.settle()
  const durable = JSON.parse(localStorage.getItem(KEY)!)
  expect(durable.notes).toEqual({})
  expect(durable.starred).toEqual({})
  expect(durable.tags).toEqual({})
  expect(durable.sets).toEqual({})
  expect(durable.log.map((e: { type: string }) => e.type)).toEqual(['mine-delete', 'set-delete'])
  lock.remove()
})

test('work on a merged question moves to the question kept, once, from storage and backups', async () => {
  // acc-advanced-002 was merged into acc-advanced-001; acc-advanced-006 into ma-accretion-065.
  const a = (at: number, verdict = 'almost') => ({ at, verdict, points: ['hit', 'missed'] })
  const stored = {
    ...empty(),
    drills: {
      'acc-advanced-001': { at: 5, verdict: 'ready', asked: ['kept'], attempts: [a(5, 'ready')] },
      'acc-advanced-002': { at: 9, verdict: 'almost', asked: ['merged'], attempts: [a(2), a(9)] },
      'acc-advanced-006': {
        at: 3,
        verdict: 'needs-work',
        asked: ['X1'],
        attempts: [a(3, 'needs-work')],
      },
      'ma-accretion-065': {
        at: 8,
        verdict: 'ready',
        asked: ['K1', 'K2'],
        attempts: [a(8, 'ready')],
      },
    },
    // Saved data may hold any key; one named like an Object built-in stays put.
    starred: { 'acc-advanced-002': true, constructor: true },
    tags: {
      'acc-advanced-001': 'mastered',
      'acc-advanced-002': 'weak',
      'acc-advanced-006': 'weak',
    },
    focus: { 'acc-advanced-002': 7 },
    notes: { 'acc-advanced-001': 'mine', 'acc-advanced-002': 'theirs' },
    sets: { s: { id: 's', name: 'S', items: ['acc-advanced-002', 'acc-advanced-001'], at: 1 } },
    log: [{ at: 1, type: 'star', id: 'acc-advanced-002' }],
    plan: {
      role: 'Investment Banking',
      interviewDate: '2026-12-01',
      weeklyGoal: 10,
      start: '2026-10-12',
      createdAt: 1,
      by: 'rules',
      summary: 'Plan',
      weeks: [
        { focus: 'Accounting', sessions: [], questions: ['ACC-105'] },
        { focus: 'Accounting', sessions: [], questions: ['ACC-31', 'ACC-1'] },
      ],
    },
  }
  localStorage.setItem(KEY, JSON.stringify({ ...stored, v: 1 }))
  const p = await import('./progress')
  const moved = p.currentProgress()
  expect(Object.keys(moved.drills).sort()).toEqual(['acc-advanced-001', 'ma-accretion-065'])
  expect(moved.drills['acc-advanced-001']).toEqual({
    at: 9,
    verdict: 'almost',
    asked: ['kept', 'merged'],
    attempts: [
      { ...a(2), from: 'acc-advanced-002' },
      a(5, 'ready'),
      { ...a(9), from: 'acc-advanced-002' },
    ],
  })
  // The kept question's own drill is newer, so its wordings stay last (the next drill avoids K2).
  expect(moved.drills['ma-accretion-065']).toEqual({
    at: 8,
    verdict: 'ready',
    asked: ['X1', 'K1', 'K2'],
    attempts: [{ ...a(3, 'needs-work'), from: 'acc-advanced-006' }, a(8, 'ready')],
  })
  expect(moved.starred).toEqual({ 'acc-advanced-001': true, constructor: true })
  // The kept question's own tag wins.
  expect(moved.tags).toEqual({ 'acc-advanced-001': 'mastered', 'ma-accretion-065': 'weak' })
  expect(moved.focus).toEqual({ 'acc-advanced-001': 7 })
  expect(moved.notes).toEqual({ 'acc-advanced-001': 'mine\n\ntheirs' })
  expect(moved.sets.s.items).toEqual(['acc-advanced-001'])
  expect(moved.log[0].id).toBe('acc-advanced-001')
  // ACC-105 was merged into ACC-31: the plan lists it once, in the first week that had it.
  expect(moved.plan?.weeks.map((w) => w.questions)).toEqual([['ACC-31'], ['ACC-1']])

  // Saved on the next write; a tab still on the old ids writes them back, and they move again
  // without doubling attempts.
  p.toggleStar('x')
  const saved = JSON.parse(localStorage.getItem(KEY)!)
  expect(saved.drills).not.toHaveProperty('acc-advanced-002')
  saved.drills['acc-advanced-002'] = stored.drills['acc-advanced-002']
  localStorage.setItem(KEY, JSON.stringify(saved))
  vi.resetModules()
  const reloaded = (await import('./progress')).currentProgress()
  expect(reloaded.drills).toEqual(moved.drills)

  // A backup made before the merge restores onto the kept questions too.
  p.restoreBackup(backup(stored))
  expect(p.currentProgress().drills).toEqual(moved.drills)
})

test('a mock with a format, its source card, an answer clock start and delivery loads; a bad format or delivery does not', async () => {
  const mock = (patch: object = {}, answer: object = {}) => ({
    id: 'm',
    role: 'Investment Banking',
    setup: {
      mix: 'behavioral',
      topics: [],
      source: 'all',
      difficulty: 'standard',
      length: 'interview',
      format: 'coffee-chat',
      from: 'coffee-chat',
    },
    startedAt: 1,
    updatedAt: 1,
    done: false,
    target: 'easy',
    current: { number: 'BEH-2', asked: 'Q', followUp: false, at: 5 },
    rounds: [
      {
        turns: [],
        answers: [
          { number: 'BEH-2', asked: 'Q', score: 9, takeaway: '', delivery: 'fail', ...answer },
        ],
      },
    ],
    ...patch,
  })
  const loaded = async (m: object) => {
    vi.resetModules()
    const p = await import('./progress')
    p.restoreBackup(backup({ ...empty(), mocks: { m } }))
    return p.currentProgress().mocks
  }
  expect(await loaded(mock())).toHaveProperty('m.setup.format', 'coffee-chat')
  expect(await loaded(mock())).toHaveProperty('m.rounds.0.answers.0.delivery', 'fail')
  expect(await loaded(mock({}, { delivery: 'meh' }))).toEqual({})
  const bad = mock()
  bad.setup.format = 'speed-dating'
  expect(await loaded(bad)).toEqual({})
})

test('badges and daily games are read back, kept in backups, and garbage is dropped', async () => {
  const good = { at: 5, solved: true, mistakes: 0 }
  localStorage.setItem(
    KEY,
    JSON.stringify({
      ...empty(),
      badges: { 'first-drill': { at: 1 }, 'Bad Id!': { at: 2 }, 'nailed-10': { at: 'soon' }, x: 3 },
      games: {
        'group-it:2026-10-07': good,
        'group-it:2026-13-45': good,
        'group-it:today': good,
        'order-up:2026-10-07': { at: 1, solved: 'yes', mistakes: 0 },
        'order-up:2026-10-08': { at: 1, solved: false, mistakes: -1 },
        'order-up:2026-10-09': { at: 1, solved: false, mistakes: 1.5 },
      },
    }),
  )
  const p = await import('./progress')
  expect(p.currentProgress().badges).toEqual({ 'first-drill': { at: 1 } })
  expect(p.currentProgress().games).toEqual({ 'group-it:2026-10-07': good })
  // They survive a backup and restore, and a save
  const text = p.backupText()
  p.resetProgress()
  expect(p.currentProgress().games).toEqual({})
  p.restoreBackup(text)
  expect(p.currentProgress().badges).toEqual({ 'first-drill': { at: 1 } })
  expect(p.currentProgress().games).toEqual({ 'group-it:2026-10-07': good })
  p.awardBadges(['first-drill', 'streak-3', 'not a slug'])
  expect(Object.keys(JSON.parse(localStorage.getItem(KEY)!).badges).sort()).toEqual([
    'first-drill',
    'streak-3',
  ])
})

test('two tabs earning the same badge or finishing the same day keep the first one', async () => {
  const lock = locks()
  const a = await import('./progress')
  vi.resetModules()
  const b = await import('./progress')
  const now = vi.spyOn(Date, 'now')
  now.mockReturnValue(1000)
  a.awardBadges(['first-game'])
  a.recordGame('group-it', '2026-10-07', { solved: true, mistakes: 1 })
  now.mockReturnValue(2000)
  b.awardBadges(['first-game', 'perfect-puzzle'])
  b.recordGame('group-it', '2026-10-07', { solved: false, mistakes: 4 })
  b.recordGame('order-up', '2026-10-07', { solved: true, mistakes: 0 })
  await lock.settle()
  const saved = JSON.parse(localStorage.getItem(KEY)!)
  expect(saved.games['group-it:2026-10-07']).toEqual({ at: 1000, solved: true, mistakes: 1 })
  expect(Object.keys(saved.games).sort()).toEqual(['group-it:2026-10-07', 'order-up:2026-10-07'])
  expect(saved.badges).toEqual({ 'first-game': { at: 1000 }, 'perfect-puzzle': { at: 2000 } })
  lock.remove()
})
