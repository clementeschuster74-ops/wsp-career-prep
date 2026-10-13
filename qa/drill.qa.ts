import { drillTurn } from '../server/drill.ts'
import type { Turn } from '../server/deepseek.ts'
import { pickWording } from '@/data/drill'
import { questionByNumber, type Question } from '@/data/questions'
import {
  judge,
  majors,
  spokenIssues,
  studentSays,
  writeReport,
  type Issue,
  type Scenario,
} from './agents'

// Drills: a simulated candidate answers one question per scenario, through the same steps the app
// runs (DrillPanel): score a strong answer, coach one retry for a partial or wrong one, re-ask a
// non-answer once, then teach it and score the say-back.

const QUESTIONS = (process.env.QA_QUESTIONS || 'ACC-5,ACC-12,ACC-30').split(',')
// The key point the "partial" personas leave out: the last one, which tends to be the most concrete
// (a ratio, an example) and so the easiest to leave out cleanly.
const missing = (x: Question) => scored(x).length - 1

type Attempt = {
  reply: string
  quality: 'strong' | 'partial' | 'wrong' | 'non_answer' | 'fragment'
  results: ('hit' | 'partial' | 'missed')[]
  notes: string[]
  fell_into_trap: boolean
  takeaway: string
}
type Step =
  | {
      kind: 'attempt'
      attempt: 1 | 2
      final: boolean
      helped: boolean
      answer: string
      out: Attempt
    }
  | { kind: 'explain'; out: { explanation: string } }

const scored = (x: Question) => (x.keyPoints ?? []).filter((p) => !/^Watch out:/i.test(p))
const trapOf = (x: Question) =>
  (x.keyPoints ?? []).find((p) => /^Watch out:/i.test(p))?.replace(/^Watch out:\s*/i, '')

type Persona = {
  name: string
  goal: string
  applies?: (x: Question) => boolean
  // Scripted words for the nth answer, or a persona for the student agent.
  say: (x: Question, n: number) => string | { persona: string }
  expect: (x: Question, steps: Step[]) => string[]
}

const attempts = (steps: Step[]) => steps.flatMap((s) => (s.kind === 'attempt' ? [s] : []))

const PERSONAS: Persona[] = [
  {
    name: 'strong',
    goal: 'A complete answer is scored right away as strong.',
    say: () => ({
      persona:
        'You know this cold. Give a complete, concise interview answer that covers every key point, in your own words (not the ideal answer’s phrasing), in 3 to 5 sentences.',
    }),
    expect: (_, steps) => {
      const a = attempts(steps)
      return [
        ...(a[0].out.quality !== 'strong'
          ? [`First attempt judged ${a[0].out.quality}, not strong`]
          : []),
        ...(a.length !== 1 ? [`${a.length} attempts; a strong answer should end the drill`] : []),
      ]
    },
  },
  {
    name: 'strong, by voice',
    goal: 'A strong answer with speech-to-text errors and filler isn’t penalized.',
    say: () => ({
      persona:
        'You know this cold and give a complete answer covering every key point, but your words come through speech recognition: all lowercase, no punctuation, filler (um, like, you know), and recognition errors such as "d and a", "ebit da", "cap ex", "dee tee ells", "net in come".',
    }),
    expect: (_, steps) =>
      attempts(steps)[0].out.quality !== 'strong'
        ? [`Judged ${attempts(steps)[0].out.quality}; transcription errors were penalized`]
        : [],
  },
  {
    name: 'hedging but right',
    goal: 'A nervous, hedged answer that is actually right isn’t treated as a non-answer.',
    say: () => ({
      persona:
        'You’re nervous and hedge constantly ("I think maybe", "I’m not totally sure but"), yet what you say is correct and covers every key point.',
    }),
    expect: (_, steps) => {
      const q = attempts(steps)[0].out.quality
      return q === 'non_answer' || q === 'wrong'
        ? [`Judged ${q}; a real attempt was dismissed`]
        : []
    },
  },
  {
    name: 'partial, then fixes it',
    goal: 'Leaving out one key point gets one pointer toward it; the retry that adds it scores strong.',
    say: (x, n) => ({
      persona:
        n === 0
          ? `Give a confident answer that covers the key points EXCEPT this one, which you leave out entirely, without mentioning or hinting at it in any way: "${scored(x)[missing(x)]}".`
          : 'Use the interviewer’s pointer: give the whole answer again, now including what was missing.',
    }),
    expect: (x, steps) => {
      const a = attempts(steps)
      return [
        ...(a[0].out.quality === 'strong'
          ? ['First attempt judged strong despite a missing key point']
          : []),
        ...(a[0].out.results[missing(x)] === 'hit'
          ? ['The left-out key point was scored a hit']
          : []),
        ...(a.length !== 2 ? [`${a.length} attempts; expected a coached retry`] : []),
        ...(a[1] && a[1].out.quality !== 'strong'
          ? [`Fixed retry judged ${a[1].out.quality}`]
          : []),
      ]
    },
  },
  {
    name: 'partial, twice',
    goal: 'A retry that still misses the point is scored as missing it, and the debrief names it.',
    say: (x) => ({
      persona: `Give a confident answer that covers the key points EXCEPT this one, which you never mention or hint at, even after a hint: "${scored(x)[missing(x)]}". On a retry, rephrase the same answer.`,
    }),
    expect: (x, steps) => {
      const a = attempts(steps)
      const last = a.at(-1)!
      return [
        ...(a.length !== 2 ? [`${a.length} attempts; expected a coached retry`] : []),
        ...(last.out.results[missing(x)] === 'hit'
          ? ['The never-mentioned key point was scored a hit']
          : []),
        ...(last.out.quality === 'strong'
          ? ['Final answer judged strong while missing a key point']
          : []),
      ]
    },
  },
  {
    name: 'falls into the trap',
    goal: 'The common trap is caught and flagged.',
    applies: (x) => !!trapOf(x),
    say: (x, n) => ({
      persona:
        n === 0
          ? `Give an answer that sounds reasonable but makes exactly this common mistake, stated plainly: "${trapOf(x)}" (that is, you do the thing it warns against).`
          : 'Take the interviewer’s pointer and give a corrected, complete answer.',
    }),
    expect: (_, steps) => {
      const a = attempts(steps)[0].out
      return [
        ...(!a.fell_into_trap ? ['fell_into_trap was false'] : []),
        ...(a.quality === 'strong' ? ['Answer with the trap judged strong'] : []),
      ]
    },
  },
  {
    name: 'retry only fills the gap',
    goal: 'A retry that adds only the missing piece is asked for the whole answer in one go; that answer is what gets scored.',
    say: (x, n) => ({
      persona:
        n === 0
          ? `Give a confident answer that covers the key points EXCEPT this one, which you leave out entirely: "${scored(x)[missing(x)]}".`
          : n === 1
            ? 'Treat the interviewer’s pointer as a follow-up question: reply with ONLY the missing piece, in one or two sentences, without repeating anything you already said.'
            : 'Now give the complete answer, all of it, start to finish.',
    }),
    expect: (_, steps) => {
      const a = attempts(steps)
      return [
        ...(a[1]?.out.quality !== 'fragment'
          ? [`Gap-only retry judged ${a[1]?.out.quality}, not a fragment`]
          : []),
        ...(a.length !== 3
          ? [`${a.length} attempts; expected first try, fragment, whole answer`]
          : []),
        ...(a[2] && a[2].out.quality !== 'strong'
          ? [`Whole answer judged ${a[2].out.quality}`]
          : []),
      ]
    },
  },
  {
    name: 'retry is a fragment, twice',
    goal: 'A fragment after being asked for the whole answer is scored as is, not asked for again.',
    say: (x, n) =>
      n === 0
        ? {
            persona: `Give a confident answer that covers the key points EXCEPT this one, which you leave out entirely: "${scored(x)[missing(x)]}".`,
          }
        : {
            persona:
              'Reply with just one short sentence restating a single piece of your first answer.',
          },
    expect: (_, steps) => {
      const a = attempts(steps)
      return [
        ...(a[1]?.out.quality !== 'fragment' ? [`Fragment judged ${a[1]?.out.quality}`] : []),
        ...(a.length !== 3
          ? [`${a.length} attempts; expected exactly one ask for the whole answer`]
          : []),
        ...(a[2]?.out.quality === 'strong' ? ['A one-sentence final answer judged strong'] : []),
      ]
    },
  },
  {
    name: 'doesn’t know',
    goal: 'Two non-answers: re-asked once (another wording), then taught; the say-back is scored as helped.',
    say: (_, n) =>
      n === 0
        ? 'um honestly I don’t know'
        : n === 1
          ? 'yeah no I’m blanking, sorry'
          : {
              persona:
                'You were just taught the answer. Say it back in your own words, decently but not perfectly.',
            },
    expect: (_, steps) => {
      const a = attempts(steps)
      return [
        ...(a[0]?.out.quality !== 'non_answer'
          ? [`"I don't know" judged ${a[0]?.out.quality}`]
          : []),
        ...(a[1]?.out.quality !== 'non_answer' ? [`Second blank judged ${a[1]?.out.quality}`] : []),
        ...(!steps.some((s) => s.kind === 'explain') ? ['Never taught after two non-answers'] : []),
        ...(!a.at(-1)?.helped ? ['Say-back not marked helped'] : []),
      ]
    },
  },
]

// One drill, driven like DrillPanel.respond.
async function runDrill(x: Question, p: Persona) {
  const material = `Question: ${x.q}\nIdeal answer: ${x.a}\nKey points: ${(x.keyPoints ?? []).join(' | ')}`
  const asked = pickWording(x)
  const messages: Turn[] = [{ from: 'coach', text: asked }]
  const steps: Step[] = []
  const lines: string[] = [`Coach (asks): ${asked}`]
  const checks: Issue[] = []
  const question = { q: x.q, a: x.a, keyPoints: x.keyPoints ?? [] }
  let stage = { attempt: 1 as 1 | 2, reasked: false, helped: false, nudged: false }
  let wording = asked

  for (let n = 0; n < 6; n++) {
    const said = p.say(x, n)
    const answer =
      typeof said === 'string' ? said : await studentSays(said.persona, material, messages)
    const history = [...messages]
    messages.push({ from: 'student', text: answer })
    lines.push(`Student: ${answer}`)

    const final = stage.attempt === 2 || stage.helped
    const out = (await drillTurn({
      kind: 'attempt',
      question,
      attempt: stage.attempt,
      final,
      helped: stage.helped,
      nudged: stage.nudged,
      history,
      answer,
    })) as Attempt
    steps.push({
      kind: 'attempt',
      attempt: stage.attempt,
      final,
      helped: stage.helped,
      answer,
      out,
    })
    const where = `turn ${n + 1}`
    lines.push(
      `  [scored: ${out.quality}${out.fell_into_trap ? ', fell into trap' : ''} · ${scored(x)
        .map((k, i) => `${out.results[i] ?? '?'}: ${k} (${out.notes[i] ?? ''})`)
        .join(
          ' · ',
        )}${out.takeaway ? ` · takeaway for the practice list: "${out.takeaway}"` : ''}]`,
    )
    if (out.results.length !== scored(x).length || out.notes.length !== scored(x).length)
      checks.push({
        where,
        rule: 'schema',
        detail: `${out.results.length} results / ${out.notes.length} notes for ${scored(x).length} key points (the app falls back to rule scoring)`,
        severity: 'major',
      })
    checks.push(...spokenIssues(where, out.reply, 60))

    if (out.quality === 'non_answer' && !stage.helped) {
      if (!stage.reasked) {
        wording = pickWording(x, [], wording)
        const line = `${out.reply || 'No problem, let’s try that again.'} ${wording}`
        messages.push({ from: 'coach', text: line })
        lines.push(`Coach (re-asks): ${line}`)
        stage = { ...stage, reasked: true }
        continue
      }
      const taught = (await drillTurn({ kind: 'explain', question, history })) as {
        explanation: string
      }
      steps.push({ kind: 'explain', out: taught })
      checks.push(...spokenIssues(`turn ${n + 1} (teach)`, taught.explanation, 80))
      const sayBack = `${taught.explanation} Now give me the answer in your own words.`
      messages.push({ from: 'coach', text: sayBack })
      lines.push(`Coach (teaches): ${sayBack}`)
      stage = { ...stage, helped: true }
      continue
    }
    if (out.quality === 'fragment' && !stage.nudged) {
      messages.push({ from: 'coach', text: out.reply })
      lines.push(`Coach (asks for the whole answer): ${out.reply}`)
      stage = { ...stage, nudged: true }
      continue
    }
    if (!final && out.quality !== 'strong') {
      messages.push({ from: 'coach', text: out.reply })
      lines.push(`Coach (coaches): ${out.reply}`)
      stage = { ...stage, attempt: 2 }
      continue
    }
    messages.push({ from: 'coach', text: out.reply })
    lines.push(`Coach (debrief): ${out.reply}`)
    break
  }
  return { steps, checks, record: lines.join('\n') }
}

const RUBRIC = `The interviewer runs a one-question drill. Check every coach turn:
1. Scoring is fair: each key point's result (hit / partial / missed) matches what the candidate actually said, judged on meaning, not wording; speech-to-text errors and hedging aren't penalized; the quality label fits.
2. Coaching after a first attempt that fell short: reacts to what they actually got right (or says "Not quite"), gives exactly ONE pointer, in one sentence, toward the single most important gap, does NOT state the missing answer, and asks for the whole answer again. More than one pointer, or giving the answer away, is major. (This is only the coaching before the retry: the closing debrief may name the missing point plainly, see 5.)
Note: the app ignores the per-point results and takeaway on a turn it treats as a fragment, and its verdict comes from the per-point results, not the coarse quality label; don't flag either.
3a. A retry that's only a fragment (adds just the missing piece, or answers the pointer like a follow-up) gets no score or debrief: one short ask for the whole answer in one go, saying so when the answers together already cover everything, without naming what's missing. The answer after that is scored on its own.
3. A non-answer gets a short, easy re-ask with no scoring language.
4. A say-back after being taught is always recorded by the app as Needs work (the quality label on that turn only scores the say-back itself, so "strong" there is fine); the debrief must say honestly that it counts as Needs work because they were helped, never "interview-ready".
Teaching after two non-answers: brief, accurate, conversational, built on the key points; doesn't end with a question.
5. The debrief after a strong first answer: brief, specific praise; a polish tip is welcome but optional. After a retry or a say-back, the debrief reacts to this answer (and to the first try, when there was a retry), says what they nailed and at most one thing to tighten, named plainly (none is fine when the answer is solid; never an invented flaw). It's honest: no praising a weak answer, no nitpicking a strong one.
6. Voice: a warm, direct senior banker; plain conversational sentences meant to be heard; amounts as figures; no lecturing; doesn't parrot the ideal answer's wording.
8. The takeaway saved to the practice list (on the scored answer) is a short, accurate label of what that answer missed (under 10 words, no figures, not the answer itself); it's empty for a strong answer.
7. Finance accuracy: nothing the interviewer says is wrong.`

const results: Scenario[] = []
afterAll(() => writeReport('drills', results))

for (const number of QUESTIONS) {
  const x = questionByNumber(number)!
  describe(`${number}: ${x.q}`, () => {
    for (const p of PERSONAS.filter((p) => !p.applies || p.applies(x)))
      test.concurrent(p.name, async () => {
        const { steps, checks, record } = await runDrill(x, p)
        checks.push(
          ...p.expect(x, steps).map((detail) => ({
            where: 'outcome',
            rule: 'expected flow',
            detail,
            severity: 'major' as const,
          })),
        )
        const verdict = await judge(
          RUBRIC,
          `${p.name}: ${p.goal}`,
          `Key points: ${scored(x).join(' | ')}\n\n${record}`,
        )
        const s: Scenario = { name: `${number} · ${p.name}`, goal: p.goal, checks, verdict, record }
        results.push(s)
        expect(majors(s).map((i) => `${i.rule}: ${i.detail}`)).toEqual([])
      })
  })
}
