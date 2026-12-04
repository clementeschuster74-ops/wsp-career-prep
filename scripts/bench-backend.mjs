// Latency of the gateway's API routes, measured the way a browser or a reverse proxy uses them:
// keep-alive connections where the server allows them. Point it at a workspace on spare ports with
// synthetic data and a synthetic provider, never at a live one: it posts usage events and reports.
//   node scripts/bench-backend.mjs http://127.0.0.1:<gateway> [--api http://127.0.0.1:<interview api>]
//     [--runs 300] [--json out.json] [--owner]
// Each route: `runs` requests one at a time, then the same number 8 at a time (4 for AI routes, the
// gateway's own limit). Reports p50, p95 and p99 in milliseconds, requests a second and bytes.
import http from 'node:http'
import { randomUUID } from 'node:crypto'
import { writeFileSync } from 'node:fs'

const args = process.argv.slice(2)
const option = (name) => (args.includes(name) ? args[args.indexOf(name) + 1] : undefined)
const gateway = new URL(args[0] ?? '')
const api = option('--api') && new URL(option('--api'))
const runs = Math.max(1, Number(option('--runs') ?? 300) || 0)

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
const cases = [
  { name: 'GET /healthz', path: '/healthz' },
  { name: 'GET /api/voice/status', path: '/api/voice/status' },
  { name: 'GET /api/drill/status', path: '/api/drill/status' },
  api && { name: 'GET /api/drill/status (direct)', path: '/api/drill/status', origin: api },
  { name: 'POST /api/drill', path: '/api/drill', body: drill, parallel: 4 },
  api && {
    name: 'POST /api/drill (direct)',
    path: '/api/drill',
    body: drill,
    origin: api,
    parallel: 4,
  },
  { name: 'GET /api/tracker', path: '/api/tracker' },
  { name: 'GET /api/bootstrap', path: '/api/bootstrap' },
  { name: 'POST /api/events', path: '/api/events', body: events },
  args.includes('--owner') && {
    name: 'GET /api/owner/summary',
    path: '/api/owner/summary?days=30',
    runs: 20,
  },
].filter(Boolean)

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
  const total = test.runs ?? runs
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

const report = {}
for (const test of cases) {
  const parallel = test.parallel ?? 8
  report[test.name] = {
    serial: await run(test, 1),
    [`parallel${parallel}`]: await run(test, parallel),
  }
  const row = report[test.name]
  for (const [mode, r] of Object.entries(row))
    console.log(
      `${test.name.padEnd(34)} ${mode.padEnd(10)} p50 ${String(r.p50).padStart(8)}  p95 ${String(r.p95).padStart(8)}  p99 ${String(r.p99).padStart(8)}  ${String(r.perSecond).padStart(6)}/s  ${String(r.bytes).padStart(7)} B  ${JSON.stringify(r.statuses)}`,
    )
}
if (option('--json')) writeFileSync(option('--json'), JSON.stringify(report, null, 2))
