// The API's time budget, run by `npm run check`: starts the workspace's four services on spare
// ports with synthetic data and a stand-in AI provider, so nothing leaves this machine, then holds
// every non-AI route to scripts/bench-backend.mjs's budget (150 ms at p95, the product's limit).
//   node scripts/check-api-speed.mjs <the assembled Resume runtime, as the Dockerfile builds it>
import { spawn } from 'node:child_process'
import { createHash } from 'node:crypto'
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'

const root = path.resolve(import.meta.dirname, '..')
const resume = path.resolve(process.argv[2] ?? '')
const temp = mkdtempSync(path.join(tmpdir(), 'wsp-api-speed-'))
const [gateway, engine, coach, api] = [28910, 28911, 28912, 28913]
// Children get this environment only, never inherited provider keys.
const environment = { PATH: process.env.PATH, HOME: process.env.HOME }

// The Applications feed, as if every board had just been read: no board is fetched.
const sources = JSON.parse(readFileSync(path.join(root, 'resume-builder/tracker_sources.json')))
const now = Date.now() / 1000
const today = new Date().toISOString().slice(0, 10)
const cities = ['New York, NY', 'San Francisco, CA', 'Chicago, IL', 'Houston, TX']
mkdirSync(path.join(temp, 'tracker'))
writeFileSync(
  path.join(temp, 'tracker/tracker.json'),
  JSON.stringify({
    v: 1,
    sources: Object.fromEntries(
      sources.map((source) => [source.id, { ok: now, tried: now, fails: 0, next: 0 }]),
    ),
    jobs: Object.fromEntries(
      Array.from({ length: 600 }, (_, i) => {
        const source = sources[i % sources.length]
        return [
          createHash('sha256').update(`${source.id}:${i}`).digest('hex').slice(0, 24),
          {
            firm: source.firm,
            role: `Summer Analyst ${i}`,
            location: cities[i % cities.length],
            url: `https://careers.example.com/${source.id}/job/${i}`,
            posted: today,
            deadline: '',
            first: today,
            last: today,
            closed: '',
            src: [source.id],
          },
        ]
      }),
    ),
  }),
)
// The Resume engine's job watch stays off, and the Coach serves its page as the Dockerfile sets it.
mkdirSync(path.join(resume, 'tmp'), { recursive: true })
writeFileSync(path.join(resume, 'tmp/eb-bb-watch.json'), '{"enabled":false,"version":1}')
const coachPage = path.join(root, 'runtime/coach/dist/index.html')
if (!existsSync(coachPage)) {
  mkdirSync(path.dirname(coachPage), { recursive: true })
  cpSync(path.join(root, 'coach/index.html'), coachPage)
}

const children = [
  [
    'python3',
    ['server.py'],
    resume,
    { PORT: engine, RESUME_APP_PORT: engine, RESUME_BIND_HOST: '127.0.0.1' },
  ],
  [
    'node',
    ['scripts/serve-dist.mjs', '--host', '127.0.0.1', '--port', coach],
    path.join(root, 'runtime/coach'),
    { PORT: coach },
  ],
  [
    'node',
    ['--import', './scripts/stand-in-provider.mjs', 'dist-api/server.mjs'],
    root,
    { PORT: api, DEEPSEEK_API_KEY: 'stand-in' },
  ],
  [
    'python3',
    [
      'resume-builder/server.py',
      '--port',
      gateway,
      '--backend-port',
      engine,
      '--coach-port',
      coach,
      '--interview-port',
      api,
    ],
    root,
    { WSP_TRACKER_DIR: path.join(temp, 'tracker'), DATABASE_URL: path.join(temp, 'workspace.db') },
  ],
].map(([command, args, cwd, extra]) => {
  const child = spawn(command, args.map(String), {
    cwd,
    env: {
      ...environment,
      ...Object.fromEntries(Object.entries(extra).map(([k, v]) => [k, String(v)])),
    },
    stdio: ['ignore', 'ignore', 'pipe'],
  })
  // Each service logs its requests on stderr: kept, and shown only if the check fails.
  child.log = ''
  child.stderr.on('data', (chunk) => (child.log = (child.log + chunk).slice(-2000)))
  return child
})
let status = 1
try {
  const origin = `http://127.0.0.1:${gateway}`
  const deadline = Date.now() + 90_000
  for (const route of [
    '/healthz',
    '/api/bootstrap',
    '/api/drill/status',
    '/coach-api/study-playlists/status',
  ])
    while (
      !(await fetch(origin + route).then(
        (response) => response.ok,
        () => false,
      ))
    ) {
      if (Date.now() > deadline) throw new Error(`${route} did not answer`)
      await new Promise((resolve) => setTimeout(resolve, 250))
    }
  // Not spawnSync: this process has to keep reading the services' logs while the benchmark runs.
  const bench = spawn(
    process.execPath,
    [
      'scripts/bench-backend.mjs',
      origin,
      '--budget',
      '150',
      '--runs',
      '40',
      '--repeat',
      '3',
      '--serial',
    ],
    { cwd: root, stdio: 'inherit', env: environment },
  )
  status = await new Promise((resolve) => bench.on('exit', resolve))
} finally {
  for (const child of children) {
    child.kill()
    if (status) console.error(`${child.spawnargs.join(' ')}\n${child.log}`)
  }
  rmSync(temp, { recursive: true, force: true })
}
process.exit(status ?? 1)
