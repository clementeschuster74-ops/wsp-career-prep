import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { CHAPTERS, CURRICULA, ROLES } from '@/data/curriculum'
import { keywords, matchLessons } from '@/data/matching'
import { TOPIC_QUESTIONS } from '@/data/questionIndex'
import { conceptTiers, sessionCoverage, topicQuestionsFor, yourList } from '@/data/relevance'

// Real outputs of the web's relevance.ts and matching.ts for the native parity tests
// (Apple/Tests/RelevanceParityTests.swift, MatchingParityTests.swift). Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/relevance-matching.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')
const numbers = (xs: { number: string }[]) => xs.map((x) => x.number)
const DEPTHS = ['focused', 'comprehensive'] as const

test('relevance goldens', () => {
  out('relevance.json', {
    lists: ROLES.flatMap((role) =>
      DEPTHS.map((depth) => {
        const list = yourList(role, depth)
        return {
          role,
          depth,
          yourList: list.map((t) => ({
            topic: t.topic,
            always: numbers(t.always),
            usually: numbers(t.usually),
            sometimes: numbers(t.sometimes),
          })),
          topicQuestionsFor: Object.fromEntries(
            CHAPTERS.map((c) => [c, numbers(topicQuestionsFor(role, depth, c))]),
          ),
        }
      }),
    ),
    conceptTiers: Object.fromEntries(
      ROLES.map((role) => [role, Object.fromEntries(conceptTiers(role))]),
    ),
    sessionCoverage: Object.fromEntries(
      ROLES.map((role) => [role, Object.fromEntries(sessionCoverage(role))]),
    ),
  })
})

test('matching goldens', () => {
  const lessons = CHAPTERS.flatMap((c) =>
    CURRICULA[c].flatMap((s) => s.lessons.map((l) => ({ s, l }))),
  )
  const questions = Object.values(TOPIC_QUESTIONS).flat()
  // What students type into "Build a session", edge cases for the word rules, and the curriculum's
  // own text (every title and intro) plus every 25th question's wording.
  const typed = [
    '',
    '   ',
    'a',
    'DCF',
    'how does a DCF work',
    'walk me through a DCF',
    'Walk me through the three financial statements',
    'how do taxes and multiples work',
    'I want to understand accretion dilution in M&A',
    'explain enterprise value vs equity value',
    'LBO returns IRR and MOIC',
    'P/E & EV/EBITDA multiples',
    'What is working capital and why does it matter for cash flow?',
    'deferred tax liabilities and NOLs',
    'boxes wishes churches classes buses gas bus class is its',
    'ses shes ches xes',
    'Taxes TAXES taxes',
    'ÉQUITY résumé naïve café',
    'İstanbul İİ KELVIN Kelvin',
    '10-K filings 2023s Q4s',
    'goodwill impairment write-down',
    'brainteaser: how many golf balls fit in a plane',
    'tell me about yourself why investment banking',
    'restructuring distressed debt chapter 11',
    'sales and trading options greeks',
    'weighted average cost of capital beta',
  ]
  const queries = [
    ...typed,
    ...lessons.flatMap(({ s, l }) => [l.title, `${l.title} ${s.title}`, l.intro]),
    ...CHAPTERS.flatMap((c) => CURRICULA[c].map((s) => s.title)),
    ...questions.filter((_, i) => i % 25 === 0).map((x) => x.q),
  ]
  const match = (query: string, limit?: number) => ({
    query,
    limit: limit ?? null,
    matches: (limit === undefined ? matchLessons(query) : matchLessons(query, limit)).map((m) => ({
      chapter: m.chapter,
      section: m.section.id,
      lesson: m.lesson.id,
      score: m.score,
      strong: m.strong,
    })),
  })
  const limits = [0, 1, 2, 10, 500, -1]
  out('matching.json', {
    keywords: queries.map((text) => ({ text, words: keywords(text) })),
    matchLessons: [
      ...queries.map((q) => match(q)),
      ...typed.flatMap((q) => limits.map((n) => match(q, n))),
    ],
  })
})
