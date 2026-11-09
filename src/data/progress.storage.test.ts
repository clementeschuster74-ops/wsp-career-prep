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
  days: {},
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
  // The bad attempt is dropped; its question keeps its own verdict and time
  expect(Object.keys(p.currentProgress().drills)).toEqual(['good', 'bad'])
  expect(p.currentProgress().drills.bad.attempts).toBeUndefined()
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
  // The bad delivery drops that attempt, not the question
  expect(Object.keys(p.currentProgress().drills).sort()).toEqual(['built', 'garbage', 'old'])
  expect(p.currentProgress().drills.garbage.attempts).toBeUndefined()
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
    // Nothing readable is refused (the old progress stays); anything else loads safely
    try {
      p.restoreBackup(backup(raw))
    } catch (e) {
      expect((e as Error).message).toMatch(/no progress/)
    }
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

test('a quota-rejected tab stays in memory instead of overwriting a later remote write', async () => {
  const p = await import('./progress')
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  const write = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new DOMException('full', 'QuotaExceededError')
  })
  p.setNote('local', 'kept this visit')
  write.mockRestore()
  localStorage.setItem(
    KEY,
    JSON.stringify({
      ...empty(),
      notes: { remote: 'durable other tab' },
      v: 1,
      _sync: { revision: 5, reset: 0, deleted: {} },
    }),
  )
  p.toggleStar('local')
  expect(p.currentProgress().notes.local).toBe('kept this visit')
  expect(JSON.parse(localStorage.getItem(KEY)!).notes.remote).toBe('durable other tab')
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
    p.restoreBackup(backup({ ...empty(), starred: { keep: true }, plan: { ...valid, ...invalid } }))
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
    p.restoreBackup(backup({ ...empty(), starred: { keep: true }, mocks: { m } }))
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

test('practice days outlast the attempts they came from', async () => {
  vi.useFakeTimers()
  try {
    const p = await import('./progress')
    const { practiceDays } = await import('./activity')
    // Eight days in a row on one question: only the last six attempts are kept
    for (let i = 0; i < 8; i++) {
      vi.setSystemTime(new Date(2026, 0, 1 + i, 12))
      p.recordDrill('q', { verdict: 'almost', points: ['hit', 'missed'] })
    }
    expect(p.currentProgress().drills.q.attempts).toHaveLength(6)
    expect(practiceDays(p.currentProgress()).size).toBe(8)
    expect(Object.keys(JSON.parse(localStorage.getItem(KEY)!).days)).toHaveLength(8)
  } finally {
    vi.useRealTimers()
  }
})

test('a rejected write is announced, so progress held only in this tab is not mistaken for saved', async () => {
  const p = await import('./progress')
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  const stored = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new DOMException('full', 'QuotaExceededError')
  })
  const { renderHook } = await import('@testing-library/react')
  const { result } = renderHook(() => p.useStorageFailed())
  expect(result.current).toBe(false)
  const { act } = await import('@testing-library/react')
  await act(async () => p.toggleStar('a'))
  expect(result.current).toBe(true)
  stored.mockRestore()
})

test('a store written by a newer build is kept before this build writes over it', async () => {
  localStorage.setItem(KEY, JSON.stringify({ ...empty(), v: 9, notes: { a: 'newer' } }))
  const p = await import('./progress')
  p.toggleStar('a')
  expect(JSON.parse(localStorage.getItem(`${KEY}-v9`)!).notes.a).toBe('newer')
})

test('a backup that is too large, or holds nothing, is refused; one that holds something restores', async () => {
  const p = await import('./progress')
  p.toggleStar('a')
  expect(() => p.readBackup('x'.repeat(p.MAX_BACKUP + 1))).toThrow(/too large/)
  // Nothing readable, or only empty fields, would just clear what is here
  for (const nothing of [{}, null, { x: 1 }, empty(), { ...empty(), starred: { a: 'yes' } }]) {
    expect(() => p.readBackup(backup(nothing))).toThrow(/no progress/)
    expect(() => p.restoreBackup(backup(nothing))).toThrow(/no progress/)
  }
  expect(p.currentProgress().starred).toEqual({ a: true })
  expect(() => p.readBackup(backup({ ...empty(), starred: { b: true } }))).not.toThrow()
  p.restoreBackup(backup({ ...empty(), starred: { b: true } }))
  expect(p.currentProgress().starred).toEqual({ b: true })
})

test('the file of the fullest store a browser holds, indented, is still within what a backup can be', async () => {
  const p = await import('./progress')
  // Five million characters of the shortest entries there are, written with Download backup’s
  // indentation
  const starred = Object.fromEntries(Array.from({ length: 345_000 }, (_, i) => [`q${i}`, true]))
  const progress = { ...empty(), starred }
  expect(JSON.stringify(progress).length).toBeGreaterThan(5_000_000)
  const file = JSON.stringify(
    { kind: 'wsp-interview-prep-progress', version: 1, progress },
    null,
    2,
  )
  expect(file.length).toBeGreaterThan(JSON.stringify(progress).length * 1.4)
  expect(file.length).toBeLessThan(p.MAX_BACKUP)
  expect(Object.keys(p.readBackup(file).progress.starred)).toHaveLength(345_000)
})

test('an id of __proto__ is skipped, so it can’t swap an object’s prototype', async () => {
  const p = await import('./progress')
  // Written as text: only parsing makes "__proto__" an ordinary key of the object
  const { progress } = p.readBackup(
    `{"kind":"wsp-interview-prep-progress","version":1,"progress":{
      "starred":{"__proto__":true,"a":true},
      "notes":{"__proto__":"x","a":"kept"},
      "drills":{"__proto__":{"verdict":"ready","at":1,"polluted":true},"d":{"verdict":"ready","at":1}}
    }}`,
  )
  expect(Object.keys(progress.drills)).toEqual(['d'])
  expect(Object.keys(progress.starred)).toEqual(['a'])
  expect(Object.keys(progress.notes)).toEqual(['a'])
  for (const kept of [progress.drills, progress.starred, progress.notes])
    expect(Object.getPrototypeOf(kept)).toBe(Object.prototype)
  expect((progress.drills as Record<string, unknown>).polluted).toBeUndefined()
})

test('a day that is not on the calendar is dropped from the days practiced and the plan’s date', async () => {
  const p = await import('./progress')
  const days = {
    '2026-02-28': true,
    '2026-02-30': true,
    '2026-04-31': true,
    '2026-13-01': true,
    '2026-2-3': true,
    '2027-02-29': true,
    '2028-02-29': true,
  }
  expect(Object.keys(p.readBackup(backup({ ...empty(), days })).progress.days ?? {})).toEqual([
    '2026-02-28',
    '2028-02-29',
  ])
  const plan = {
    role: 'Investment Banking',
    interviewDate: '2026-02-30',
    weeklyGoal: 3,
    weeks: [],
  }
  expect(p.readBackup(backup({ ...empty(), days, plan })).progress.plan).toBeUndefined()
})

test('a question whose attempts can’t be read keeps its own verdict and time, unless those are unreadable too', async () => {
  const p = await import('./progress')
  const { drills } = p.readBackup(
    backup({
      ...empty(),
      starred: { keep: true },
      drills: {
        // Every attempt unreadable
        a: { at: 2, verdict: 'ready', attempts: [{ points: 'oops' }, null] },
        // The shape saved before attempts were kept
        b: { at: 3, verdict: 'almost' },
        // Its own verdict unreadable
        c: { at: 4, verdict: 'great', attempts: [{ at: 1, verdict: 'ready', points: ['hit'] }] },
        // Its own time unreadable
        d: { verdict: 'ready', attempts: [] },
      },
    }),
  ).progress
  expect(drills).toEqual({
    a: { at: 2, verdict: 'ready' },
    b: { at: 3, verdict: 'almost' },
  })
})

test('the copy of a newer store follows the store, and is dropped by Reset but not by a restore', async () => {
  const written = (note: string) => JSON.stringify({ ...empty(), v: 9, notes: { a: note } })
  const copied = () => JSON.parse(localStorage.getItem(`${KEY}-v9`) ?? 'null')?.notes.a
  localStorage.setItem(KEY, written('first'))
  localStorage.setItem(`${KEY}-unreadable`, '{')
  const p = await import('./progress')
  expect(copied()).toBe('first')
  // The newer build saves again, in another tab: the copy follows
  localStorage.setItem(KEY, written('second'))
  window.dispatchEvent(new StorageEvent('storage', { key: KEY }))
  expect(copied()).toBe('second')
  // A store that is already copied isn’t copied again
  const set = vi.spyOn(Storage.prototype, 'setItem')
  window.dispatchEvent(new StorageEvent('storage', { key: KEY }))
  expect(set).not.toHaveBeenCalled()
  set.mockRestore()
  // This build writing over it, or a backup restored, leaves the copy
  p.toggleStar('a')
  expect(copied()).toBe('second')
  p.restoreBackup(backup({ ...empty(), starred: { d: true } }))
  expect(copied()).toBe('second')
  // Reset clears the copies with everything else, and only the copies
  p.resetProgress()
  expect(localStorage.getItem(`${KEY}-v9`)).toBeNull()
  expect(localStorage.getItem(`${KEY}-unreadable`)).toBe('{')
})

test('with nowhere to keep the copy of a newer store, this build leaves that store alone', async () => {
  const newer = JSON.stringify({ ...empty(), v: 9, notes: { a: 'newer' } })
  localStorage.setItem(KEY, newer)
  vi.spyOn(console, 'warn').mockImplementation(() => {})
  const setItem = Storage.prototype.setItem
  vi.spyOn(Storage.prototype, 'setItem').mockImplementation(function (
    this: Storage,
    key: string,
    value: string,
  ) {
    if (key === `${KEY}-v9`) throw new DOMException('full', 'QuotaExceededError')
    setItem.call(this, key, value)
  })
  const p = await import('./progress')
  const { renderHook } = await import('@testing-library/react')
  const { result } = renderHook(() => p.useStorageFailed())
  expect(result.current).toBe(true)
  p.toggleStar('a')
  // The student still sees it, and the newer store is as it was
  expect(p.currentProgress().starred).toEqual({ a: true })
  expect(localStorage.getItem(KEY)).toBe(newer)
})

test('one unreadable attempt is dropped, not the question\u2019s whole history', async () => {
  const p = await import('./progress')
  p.restoreBackup(
    backup({
      ...empty(),
      drills: {
        q: {
          at: 2,
          verdict: 'ready',
          attempts: [
            { at: 1, verdict: 'ready', points: ['hit'] },
            { at: 2, verdict: 'ready', points: ['hit'], delivery: 'maybe' },
          ],
        },
      },
    }),
  )
  expect(p.currentProgress().drills.q.attempts).toEqual([
    { at: 1, verdict: 'ready', points: ['hit'] },
  ])
})

test('study conversations keep the newest 100, and the newest 200 messages of each', async () => {
  const p = await import('./progress')
  const say = (n: number) =>
    Array.from({ length: n }, (_, i) => ({ from: 'student' as const, text: `m${i}` }))
  for (let i = 0; i < 101; i++) {
    p.saveConversation({
      id: `c${i}`,
      lessonId: 'l',
      startedAt: 1,
      origin: { kind: 'session' },
      messages: say(i === 100 ? 250 : 1),
      current: null,
      covered: [],
    })
  }
  const kept = Object.keys(p.currentProgress().conversations)
  expect(kept).toHaveLength(100)
  expect(kept).not.toContain('c0')
  expect(p.conversationById('c100')?.messages).toHaveLength(200)
  expect(p.conversationById('c100')?.messages[0].text).toBe('m50')
})
