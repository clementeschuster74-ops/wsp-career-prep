// Compare complete public retrieval outputs, then measure the same corpus in isolated 64 MB workers.
// Usage: node scripts/check-retrieval-performance.mjs BASELINE_MODULE_OR_GIT_REF [CANDIDATE_MODULE]
// No providers, servers, files written, caches, or timing-based pass/fail threshold.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { execFileSync } from 'node:child_process'
import { readFile } from 'node:fs/promises'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { performance } from 'node:perf_hooks'
import { buildQuestionArtifacts } from '../runtime/coach/scripts/question-bank-core.mjs'

const root = fileURLToPath(new URL('../', import.meta.url))
const modulePath = 'runtime/coach/src/services/bankQuestionRetriever.js'
const hash = (value) => createHash('sha256').update(value).digest('hex')
const queries = [
  'Find questions about DCF',
  'discounted cash flows',
  'Explain enterprise value and then quiz me on WACC',
  'Give me 6 accounting questions',
  'hard LBO questions',
  'P.P.E., dépréciation & amortization',
  'Équity value / enterprise value!',
  'explain purchase price allocation; quiz me on capex',
  'free cash flows',
  'net working capital',
  'M&A merger acquisition',
  'Find three easy valuation questions',
  'ACC-1',
  'legacy-acc1',
  'Build an investment banking prep plan',
  'red book page 10',
  'unicorn rainbows',
  '',
  'x'.repeat(12_001),
]

async function loadModule(reference) {
  let source
  try {
    source = await readFile(resolve(root, reference), 'utf8')
  } catch (error) {
    if (error.code !== 'ENOENT') throw error
    source = execFileSync('git', ['show', `${reference}:${modulePath}`], {
      cwd: root,
      encoding: 'utf8',
    })
  }
  return {
    sourceHash: hash(source),
    module: await import(`data:text/javascript;base64,${Buffer.from(source).toString('base64')}`),
  }
}

async function worker(reference) {
  const { module, sourceHash } = await loadModule(reference)
  const readJson = async (name) =>
    JSON.parse(await readFile(resolve(root, 'runtime/coach/src/data', name), 'utf8'))
  const questions = await readJson('questions.json')
  const aliases = {
    ...(await readJson('questionBankAliases.json')),
    'legacy-acc1': 'ACC-1',
    'legacy-chain': 'legacy-acc1',
  }
  const { manifest, revisions } = buildQuestionArtifacts({
    primary: questions,
    tailored: await readJson('bankQuestionIndex.generated.json'),
    aliases,
  })
  const index = module.createBankQuestionRetriever({
    questions,
    aliases,
    catalogVersion: manifest.catalogVersion,
    revisions,
  })
  const cases = queries.map((text) => ({ text }))
  for (const text of queries.slice(0, 12)) {
    cases.push(
      { text, limit: 1 },
      { text, questionIds: questions.filter((_, i) => i % 7 === 0).map((q) => q.id) },
    )
  }
  cases.push(
    { text: 'DCF', catalogVersion: 'stale' },
    { text: 'DCF', limit: 0 },
    { text: 'DCF', questionIds: [] },
  )
  // A late canonical record still needs full diversity ranking when a subset is requested.
  const lateAccounting = questions.filter((question) => question.section === 'Accounting').at(-1).id
  const lateSubset = { text: 'accounting', questionIds: [lateAccounting], limit: 1 }
  cases.push(
    lateSubset,
    { text: 'accounting', questionIds: [] },
    { text: 'accounting', questionIds: 'invalid' },
  )
  for (const limit of [1, 2, 3, 4, 5, 6])
    cases.push({ text: 'accounting', limit }, { text: 'DCF and then quiz me on WACC', limit })
  assert.equal(index.searchDetailed(lateSubset).results[0]?.questionId, lateAccounting)
  const detailed = cases.map((query) => index.searchDetailed(query))
  const simple = cases.map((query) => index.search(query))
  const study = queries.map((text) => index.searchStudyCandidates({ text, limit: 300 }))
  const ids = ['ACC-1', 'legacy-acc1', 'legacy-chain', questions.at(-1).id, 'missing', '', null]
  const references = ids.map((questionId) => ({ questionId }))
  const contexts = [
    index.createContexts(references),
    index.createContexts(references, {
      answerAccess: 'revealed',
      validatedRevealedQuestionIds: ['legacy-chain'],
    }),
    index.createContexts(
      [{ questionId: 'ACC-1', catalogVersion: manifest.catalogVersion, ...revisions['ACC-1'] }],
      { requireCurrentRevision: true },
    ),
    index.createContexts([{ questionId: 'ACC-1', catalogVersion: 'stale' }]),
    index.createContexts([{ questionId: 'ACC-1', promptRevision: 'stale' }]),
    index.createContexts([{ questionId: 'ACC-1', answerRevision: 'stale' }]),
  ]
  assert.equal(index.lookup('legacy-chain').id, 'ACC-1')
  assert.equal(index.lookup('missing'), null)
  assert.equal(contexts[0][0].answerAccess, 'hidden')
  assert(!('answer' in contexts[0][0]), 'Hidden context must not leak the canonical answer')
  assert.equal(contexts[1][0].answerAccess, 'revealed')
  assert.equal(contexts[1][0].answer, index.lookup('ACC-1').answer)
  assert.equal(contexts[2].length, 1)
  for (const result of contexts.slice(3)) assert.deepEqual(result, [])
  assert(study.every((result) => result.length <= 300))
  assert(
    study.some((result) => result.length === 300),
    'Exercise the full study-candidate limit',
  )
  const serialized = JSON.stringify({
    detailed,
    simple,
    study,
    lookup: ids.map((id) => index.lookup(id)),
    canonical: ids.map((id) => index.canonicalizeId(id)),
    contexts,
  })
  const samples = []
  const benchmarkQueries = queries.slice(0, 12)
  // Warm each path before collecting per-query latency; correctness output is not timed.
  for (const text of benchmarkQueries) index.searchDetailed({ text })
  global.gc()
  const retained = process.memoryUsage()
  let peakHeap = retained.heapUsed,
    peakRss = retained.rss
  for (let pass = 0; pass < 5; pass++) {
    for (const text of benchmarkQueries) {
      const started = performance.now()
      index.searchDetailed({ text })
      samples.push(performance.now() - started)
      const memory = process.memoryUsage()
      peakHeap = Math.max(peakHeap, memory.heapUsed)
      peakRss = Math.max(peakRss, memory.rss)
    }
  }
  samples.sort((a, b) => a - b)
  return {
    sourceHash,
    serialized,
    measurements: {
      samples: samples.length,
      medianMs: samples[Math.floor(samples.length / 2)],
      p95Ms: samples[Math.ceil(samples.length * 0.95) - 1],
      retainedHeapBytes: retained.heapUsed,
      peakObservedHeapBytes: peakHeap,
      peakObservedRssBytes: peakRss,
      maxRssKiB: process.resourceUsage().maxRSS,
    },
  }
}

if (process.argv[2] === '--worker') {
  console.log(JSON.stringify(await worker(process.argv[3])))
} else {
  const [baselineRef, candidateRef = modulePath] = process.argv.slice(2)
  assert(baselineRef, 'Pass an immutable baseline module path or Git commit')
  const run = (ref) =>
    JSON.parse(
      execFileSync(
        process.execPath,
        [
          '--max-old-space-size=64',
          '--max-semi-space-size=4',
          '--expose-gc',
          fileURLToPath(import.meta.url),
          '--worker',
          ref,
        ],
        { cwd: root, encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 },
      ),
    )
  const baseline = run(baselineRef)
  const candidate = run(candidateRef)
  assert.equal(
    hash(candidate.serialized),
    hash(baseline.serialized),
    'Retrieval output, ordering, scores, contexts or authority changed',
  )
  assert.deepEqual(
    JSON.parse(candidate.serialized),
    JSON.parse(baseline.serialized),
    'Retrieval output, ordering, scores, contexts or authority changed',
  )
  assert.equal(
    candidate.serialized,
    baseline.serialized,
    'Serialized public output must remain byte-identical',
  )
  console.log(
    JSON.stringify(
      {
        baselineSourceSha256: baseline.sourceHash,
        candidateSourceSha256: candidate.sourceHash,
        identicalOutputBytes: Buffer.byteLength(candidate.serialized),
        outputSha256: hash(candidate.serialized),
        baseline: baseline.measurements,
        candidate: candidate.measurements,
      },
      null,
      2,
    ),
  )
}
