// Latency of the gateway's API routes, measured the way a browser or a reverse proxy uses them:
// keep-alive connections where the server allows them. Point it at a workspace on spare ports with
// synthetic data and a synthetic provider, never at a live one: it posts usage events and reports.
//   node scripts/bench-backend.mjs http://127.0.0.1:<gateway> [--api http://127.0.0.1:<interview api>]
//     [--runs 300] [--repeat 5] [--budget 150] [--serial] [--json out.json] [--owner]
//     [--only /api/analyze]
// Each route: `runs` requests one at a time, then (without --serial) the same number 8 at a time (4
// for AI routes, the gateway's own limit), `repeat` times over. Reports the median across repeats
// of p50, p95 and p99 in milliseconds, requests a second and bytes. With --budget, exits 1 when a
// non-AI route's p95, one request at a time, is over that many milliseconds (the product's limit is
// 150), or over its own `limit` below where a route is known to be slower.
import http from 'node:http'
import { randomUUID } from 'node:crypto'
import { writeFileSync } from 'node:fs'

const args = process.argv.slice(2)
const option = (name) => (args.includes(name) ? args[args.indexOf(name) + 1] : undefined)
const gateway = new URL(args[0] ?? '')
const api = option('--api') && new URL(option('--api'))
const runs = Math.max(1, Number(option('--runs') ?? 300) || 0)
const repeat = Math.max(1, Number(option('--repeat') ?? 1) || 0)
const budget = Number(option('--budget')) || 0

const id = () => randomUUID()
const events = () => ({
  visitor: id(),
  session: id(),
  role: 'Investment Banking',
  device: 'desktop',
  events: Array.from({ length: 20 }, (_, i) => ({
    id: id(),
    name: i % 4 ? 'view' : 'drill',
    page: 'questions',
    target: `ACC-${1 + (i % 90)}`,
    ...(i % 4 ? { value: 30 } : { value: 7, detail: 'Almost There', points: 'hpm' }),
    age: i * 1000,
  })),
})
const drill = () => ({
  kind: 'chat',
  question: { q: 'Walk me through a DCF.', a: 'Project cash flows, discount them.', keyPoints: [] },
  points: [],
  history: [],
  text: 'Why discount at WACC?',
})
// The Resume Builder's own requests carry the résumé being edited: the demo one it opens with.
const resume = await fetch(new URL('/api/bootstrap', gateway))
  .then((response) => response.json())
  .then((boot) => () => ({ resume: boot.canonicalResume, sourceText: '' }))
const cases = [
  { name: 'GET /healthz', path: '/healthz' },
  { name: 'GET /version', path: '/version' },
  { name: 'GET /api/voice/status', path: '/api/voice/status' },
  { name: 'GET /api/drill/status', path: '/api/drill/status' },
  api && { name: 'GET /api/drill/status (direct)', path: '/api/drill/status', origin: api },
  { name: 'POST /api/drill', path: '/api/drill', body: drill, parallel: 4, ai: true },
  api && {
    name: 'POST /api/drill (direct)',
    path: '/api/drill',
    body: drill,
    origin: api,
    parallel: 4,
    ai: true,
  },
  { name: 'GET /api/tracker', path: '/api/tracker' },
  { name: 'GET /api/bootstrap', path: '/api/bootstrap' },
  { name: 'GET /api/firm-directory', path: '/api/firm-directory' },
  // Over the product's 150 ms, and held to these until they are brought under it: the check builds
  // the resume's PDF and reads it back (about 210 ms), the Word export checks page fit first (160).
  { name: 'POST /api/analyze', path: '/api/analyze', body: resume, runs: 60, limit: 320 },
  { name: 'POST /api/validate', path: '/api/validate', body: resume },
  { name: 'POST /api/audit', path: '/api/audit', body: resume, runs: 60 },
  { name: 'POST /api/pdf', path: '/api/pdf', body: resume, runs: 60 },
  { name: 'POST /api/docx', path: '/api/docx', body: resume, runs: 60, limit: 250 },
  { name: 'GET /coach-api/study-playlists/status', path: '/coach-api/study-playlists/status' },
  { name: 'POST /api/events', path: '/api/events', body: events },
  args.includes('--owner') && {
    name: 'GET /api/owner/summary',
    path: '/api/owner/summary?days=30',
    runs: 20,
  },
]
  .filter(Boolean)
  .filter((test) => test.name.includes(option('--only') ?? ''))

function once(agent, origin, test) {
  const body = test.body && JSON.stringify(test.body())
  const start = performance.now()
  return new Promise((resolve) => {
    const request = http.request(
      {
        agent,
        host: origin.hostname,
        port: origin.port,
        path: test.path,
        method: body ? 'POST' : 'GET',
        headers: {
          Origin: origin.origin,
          'Accept-Encoding': 'gzip',
          ...(body && {
            'Content-Type': 'application/json',
            'Content-Length': Buffer.byteLength(body),
          }),
        },
      },
      (response) => {
        let bytes = 0
        response.on('data', (chunk) => (bytes += chunk.length))
        // 'close' also follows a reply cut off part-way, which is counted as a failure (status 0).
        response.on('close', () =>
          resolve({
            ms: performance.now() - start,
            status: response.complete ? response.statusCode : 0,
            bytes,
          }),
        )
      },
    )
    request.on('error', () => resolve({ ms: performance.now() - start, status: 0, bytes: 0 }))
    request.end(body)
  })
}

async function run(test, parallel) {
  const origin = test.origin ?? gateway
  const agent = new http.Agent({ keepAlive: true, maxSockets: parallel })
  const total = Math.min(runs, test.runs ?? runs)
  for (let i = 0; i < Math.min(20, total); i++) await once(agent, origin, test)
  const results = []
  const start = performance.now()
  let next = 0
  await Promise.all(
    Array.from({ length: parallel }, async () => {
      while (next++ < total) results.push(await once(agent, origin, test))
    }),
  )
  const seconds = (performance.now() - start) / 1000
  agent.destroy()
  const ms = results.map((r) => r.ms).sort((a, b) => a - b)
  const at = (p) => Number(ms[Math.min(ms.length - 1, Math.floor(p * ms.length))].toFixed(2))
  const statuses = {}
  for (const r of results) statuses[r.status] = (statuses[r.status] ?? 0) + 1
  return {
    p50: at(0.5),
    p95: at(0.95),
    p99: at(0.99),
    perSecond: Math.round(results.length / seconds),
    bytes: results.at(-1).bytes,
    statuses,
  }
}

const median = (values) => values.sort((a, b) => a - b)[Math.floor(values.length / 2)]
const report = {}
const over = []
for (const test of cases) {
  const parallel = test.parallel ?? 8
  const modes = { serial: [], ...(!args.includes('--serial') && { [`parallel${parallel}`]: [] }) }
  for (let i = 0; i < repeat; i++) {
    modes.serial.push(await run(test, 1))
    modes[`parallel${parallel}`]?.push(await run(test, parallel))
  }
  const row = (report[test.name] = {})
  for (const [mode, results] of Object.entries(modes)) {
    const statuses = {}
    for (const result of results)
      for (const [status, count] of Object.entries(result.statuses))
        statuses[status] = (statuses[status] ?? 0) + count
    const r = (row[mode] = {
      ...Object.fromEntries(
        ['p50', 'p95', 'p99', 'perSecond', 'bytes'].map((key) => [
          key,
          median(results.map((result) => result[key])),
        ]),
      ),
      statuses,
    })
    console.log(
      `${test.name.padEnd(38)} ${mode.padEnd(10)} p50 ${String(r.p50).padStart(8)}  p95 ${String(r.p95).padStart(8)}  p99 ${String(r.p99).padStart(8)}  ${String(r.perSecond).padStart(6)}/s  ${String(r.bytes).padStart(7)} B  ${JSON.stringify(r.statuses)}`,
    )
  }
  // A route that fails is not a fast route: anything but a 2xx counts against the budget too.
  if (
    budget &&
    !test.ai &&
    (row.serial.p95 > (test.limit ?? budget) ||
      Object.keys(row.serial.statuses).some((status) => status[0] !== '2'))
  )
    over.push(
      `${test.name}: p95 ${row.serial.p95} ms (limit ${test.limit ?? budget}), statuses ${JSON.stringify(row.serial.statuses)}`,
    )
}
if (option('--json')) writeFileSync(option('--json'), JSON.stringify(report, null, 2))
if (over.length) {
  console.error(
    `Over the time budget for non-AI routes (p95, one request at a time):\n${over.join('\n')}`,
  )
  process.exit(1)
}
