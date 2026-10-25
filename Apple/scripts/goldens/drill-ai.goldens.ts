import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { expect, test, vi } from 'vitest'
import { CHAPTERS } from '@/data/curriculum'
import { isWatchOut } from '@/data/drill'
import { setNote } from '@/data/progress'
import { TOPIC_QUESTIONS, questionById } from '@/data/questions'
import { aiAttempt, aiChat, aiExplain } from '@/lib/drillAI'
import { checkDrill } from '../../../server/validation'

// Real request bodies and reply checks of the web's src/lib/drillAI.ts for the native parity test
// (Apple/Tests/DrillAITests.swift): every attempt turn shape, chat and explain, with and without
// the student's note, on real bank questions, and whether the server's checkDrill accepts each
// body. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/drill-ai.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

type Turn = { from: 'coach' | 'student'; text: string }

test('drillAI goldens', async () => {
  // Every AI body carries the student model (lib/withLearner), which is dated: fix the day.
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.setSystemTime(Date.UTC(2026, 9, 15, 12))
  const bank = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
  const ids = [
    'acc-statements-001',
    'acc-statements-002',
    ...bank.filter((_, i) => i % 150 === 75).map((x) => x.id),
  ]
  const noted = 'acc-statements-002'
  const note = 'Synthetic note: start from net income.'
  setNote(noted, note)

  // The stubbed gateway replies with `next` and records every body sent.
  let next: unknown = null
  const bodies: unknown[] = []
  vi.stubGlobal(
    'fetch',
    vi.fn(async (_url: RequestInfo | URL, init?: RequestInit) => {
      bodies.push(JSON.parse(String(init?.body)))
      return { ok: true, json: async () => next }
    }),
  )
  const send = async (reply: unknown, call: () => Promise<unknown>) => {
    next = reply
    const result = await call()
    return { body: bodies.at(-1), accepted: result !== null }
  }

  const history: Turn[] = [
    { from: 'coach', text: 'Walk me through it.' },
    { from: 'student', text: 'Synthetic first answer' },
  ]
  const turns = [
    { attempt: 1 as const, final: false, helped: false, history: [], answer: 'Synthetic answer' },
    { attempt: 2 as const, final: true, helped: false, history, answer: 'Synthetic retry' },
    { attempt: 2 as const, final: true, helped: false, nudged: true, history, answer: 'More' },
    { attempt: 2 as const, final: true, helped: false, nudged: false, history, answer: 'More' },
    { attempt: 2 as const, final: true, helped: true, history, answer: 'In my words' },
  ]

  const cases = []
  for (const id of ids) {
    const x = questionById(id)!
    const must = (x.keyPoints ?? []).filter((p) => !isWatchOut(p))
    const reply = (quality: string, n: number) => ({
      quality,
      results: Array.from({ length: n }, (_, i) => ['hit', 'partial', 'missed'][i % 3]),
      notes: Array.from({ length: n }, (_, i) => `Note ${i + 1}`),
      fell_into_trap: false,
      takeaway: 'Synthetic takeaway',
      missed: [],
      reply: 'Synthetic reply',
    })
    const attempts = []
    for (const turn of turns) {
      const strong = await send(reply('strong', must.length), () => aiAttempt(x, turn))
      const fragment = await send(reply('fragment', must.length), () => aiAttempt(x, turn))
      const extra = await send(reply('partial', must.length + 1), () => aiAttempt(x, turn))
      expect(strong.body).toEqual(fragment.body)
      attempts.push({
        turn,
        body: strong.body,
        server: !!checkDrill(strong.body),
        accepted: { strong: strong.accepted, fragment: fragment.accepted, extra: extra.accepted },
      })
    }
    const points = must.map((point, i) => ({ point, result: i % 2 ? 'missed' : 'hit' }) as const)
    const chatReply = { reply: 'Synthetic reply', off_topic: false, wants_retry: true }
    const chat = await send(chatReply, () => aiChat(x, points, history, 'Why does that matter?'))
    const chatExtra = await send({ ...chatReply, note: '' }, () =>
      aiChat(x, points, history, 'Why does that matter?'),
    )
    const explain = await send({ explanation: 'Synthetic explanation' }, () => aiExplain(x, history))
    const explainBad = await send({ explanation: 7 }, () => aiExplain(x, history))
    cases.push({
      id,
      attempts,
      chat: {
        points,
        history,
        text: 'Why does that matter?',
        body: chat.body,
        server: !!checkDrill(chat.body),
        accepted: { valid: chat.accepted, extra: chatExtra.accepted },
      },
      explain: {
        history,
        body: explain.body,
        server: !!checkDrill(explain.body),
        accepted: { valid: explain.accepted, wrongType: explainBad.accepted },
      },
    })
  }

  // DrillPanel passes AI-scored points, which carry each point's note; the server's chat check
  // allows only point and result on a point.
  const x = questionById(ids[0])!
  const withNote = {
    kind: 'chat',
    question: { q: x.q, a: x.a, keyPoints: x.keyPoints ?? [] },
    points: [{ point: 'p', result: 'hit', note: 'n' }],
    history: [],
    text: 't',
  }
  out('drill-ai.json', {
    noted,
    note,
    cases,
    serverAcceptsPointNotes: !!checkDrill(withNote),
  })
  vi.unstubAllGlobals()
})
