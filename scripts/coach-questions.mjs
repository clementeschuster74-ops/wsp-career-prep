// The embedded Coach's question data, generated from the main Question Bank (src/data/questions)
// so the Coach uses exactly the app's questions. build-coach.mjs embeds every file in the Coach
// bundle and writes SERVER_FILES to runtime/coach/src/data for the Coach server.
import { createServer } from 'vite'
import { questionData } from './question-data.mjs'
import {
  assertCatalogLock,
  buildQuestionArtifacts,
} from '../runtime/coach/scripts/question-bank-core.mjs'

export const SERVER_FILES = [
  'questions.json',
  'questionBankManifest.generated.json',
  'questionBankCatalog.lock.json',
  'bankQuestionIndex.generated.json',
  'questionBankAliases.json',
]
// The Coach's retriever finds exact IDs shaped like its old ones (A1.1); match the app's
// (ACC-1, which queries normalize to "acc 1"). Applied to the bundle by build-coach.mjs and to the
// server copy by package-runtime.mjs.
export const RETRIEVER_ID_SEARCH = ['/\\b[a-z]+\\d+\\.\\d+\\b/g', '/\\b[a-z]+ \\d+\\b/g']
// The Coach's sheet label for each topic, as its original corpus named them.
const SHEETS = {
  Accounting: 'Accounting',
  'EV / Equity Value / Capital Structure': 'EV & Capital',
  Valuation: 'Valuation',
  'M&A': 'M&A',
  'LBO / Sponsors': 'LBO & Sponsors',
  'Financial Modeling / Excel Logic': 'Modeling & Excel',
  'Corporate Finance / Markets': 'Corp Fin & Markets',
  Brainteasers: 'Brainteasers',
  'Industry / Deal Judgment': 'Industry Deal Judgment',
  'Behavioral / Practical Judgment': 'Behavioral',
}

export async function coachQuestionData(root) {
  // A dev server sets NODE_ENV=development; restore it so a later production build stays production.
  const nodeEnv = process.env.NODE_ENV
  const server = await createServer({
    root,
    configFile: false,
    plugins: [questionData()],
    logLevel: 'error',
    appType: 'custom',
    resolve: { alias: { '@': `${root}/src` } }, // the app's `@/` imports (as in vite.config.ts)
    optimizeDeps: { noDiscovery: true },
    server: { middlewareMode: true, hmr: false, watch: null },
  })
  let TOPIC_QUESTIONS, CHAPTERS, CURRICULA, CONCEPTS, conceptsOf
  try {
    ;({ TOPIC_QUESTIONS } = await server.ssrLoadModule('/src/data/questions.ts'))
    ;({ CHAPTERS, CURRICULA } = await server.ssrLoadModule('/src/data/curriculum.ts'))
    ;({ CONCEPTS, conceptsOf } = await server.ssrLoadModule('/src/data/focus.ts'))
  } finally {
    await server.close()
    if (nodeEnv === undefined) delete process.env.NODE_ENV
    else process.env.NODE_ENV = nodeEnv
  }
  const subtopics = Object.fromEntries(
    CHAPTERS.flatMap((c) => CURRICULA[c].map((s) => [s.id, s.title])),
  )
  // The app's order: by topic, then number.
  const questions = CHAPTERS.flatMap((section) =>
    TOPIC_QUESTIONS[section].map((x) => {
      const subtopic = subtopics[x.id.replace(/-\d+$/, '')]
      // The concepts its key points test (titles can hold commas), else its subtopic.
      const concept =
        [...new Set(conceptsOf(x))].map((id) => CONCEPTS[id].title).join('; ') || subtopic
      return {
        id: x.number,
        difficulty: x.difficulty[0].toUpperCase() + x.difficulty.slice(1),
        section,
        sheet: SHEETS[section],
        subtopic,
        concept,
        question: x.q,
        answer: x.a,
        must: x.keyPoints.map((point) => `• ${point}`).join('\n'),
        notes: '',
      }
    }),
  )
  const aliases = Object.fromEntries(
    CHAPTERS.flatMap((c) =>
      TOPIC_QUESTIONS[c].flatMap((x) => (x.aliases ?? []).map((a) => [a, x.number])),
    ),
  )
  // The app has no reported bank sightings, so the Coach's bank tags stay empty.
  const bankIndex = {
    schemaVersion: 1,
    version: 'main-question-bank',
    source: 'Wall Street Prep Question Bank',
    setCount: 0,
    countRange: [12, 16],
    banks: [],
    questionIdsByBank: {},
  }
  const { manifest, revisions } = buildQuestionArtifacts({
    primary: questions,
    tailored: bankIndex,
    aliases,
  })
  const lock = {
    schemaVersion: 1,
    acceptedIds: manifest.ids,
    catalogVersion: manifest.catalogVersion,
  }
  assertCatalogLock(manifest, lock)
  const count = (key) =>
    Object.fromEntries(
      [...new Set(questions.map((q) => q[key]))].map((v) => [
        v,
        questions.filter((q) => q[key] === v).length,
      ]),
    )
  // Same starter rule as the Coach's own: the first four Accounting questions of each difficulty.
  const starter = new Set(
    ['Easy', 'Medium', 'Hard'].flatMap((d) =>
      questions.filter((q) => q.section === 'Accounting' && q.difficulty === d).slice(0, 4),
    ),
  )
  const progressive = {
    questionBank: questions.filter((q) => starter.has(q)),
    questionMeta: {
      total: questions.length,
      sections: manifest.sections,
      difficulties: count('difficulty'),
      sheets: count('sheet'),
      sourceLabel: 'Wall Street Prep Question Bank',
    },
    bankMocks: bankIndex,
    reviewableQuestionIds: questions.map((q) => q.id),
  }
  return {
    'questions.json': questions,
    'questionBankManifest.generated.json': manifest,
    'questionBankCatalog.lock.json': lock,
    'bankQuestionIndex.generated.json': bankIndex,
    'questionBankAliases.json': aliases,
    'questionFieldRevisions.generated.json': revisions,
    'progressiveData.generated.json': progressive,
    // No bank aliases or sightings to retrieve by; the Coach accepts null.
    'questionRetrieval.generated.json': null,
  }
}
