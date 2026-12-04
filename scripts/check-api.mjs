import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { readdir } from 'node:fs/promises'

// The API serves no public/ files; scripts/build-api.mjs sets publicDir: false.
assert.deepEqual(
  (await readdir('dist-api')).sort(),
  ['assets', 'server.mjs'],
  'dist-api holds only the server and its chunks',
)

// Every child has an allowlisted environment and synthetic transport, never inherited provider keys.
const environment = {
  PATH: process.env.PATH,
  HOME: process.env.HOME,
  PORT: '0',
  WSP_WORKSPACE_ORIGIN: 'http://127.0.0.1:1',
}
async function start(args, extra = {}) {
  const child = spawn(process.execPath, args, {
    env: { ...environment, ...extra },
    stdio: ['ignore', 'pipe', 'pipe'],
  })
  let output = '',
    errors = ''
  child.stdout.on('data', (chunk) => {
    output += chunk
  })
  child.stderr.on('data', (chunk) => {
    errors += chunk
  })
  const deadline = Date.now() + 15_000
  while (!output.match(/http:\/\/127\.0\.0\.1:\d+/)) {
    assert.equal(child.exitCode, null, errors)
    if (Date.now() >= deadline) {
      child.kill()
      throw new Error('Listener did not start')
    }
    await new Promise((resolve) => setTimeout(resolve, 20))
  }
  return { child, origin: output.match(/http:\/\/127\.0\.0\.1:\d+/)[0], output: () => output }
}
async function stop(child) {
  if (child.exitCode !== null) return
  const exited = once(child, 'exit')
  child.kill('SIGTERM')
  await exited
}
async function boundaries(origin) {
  for (const [path, status] of [
    ['/api/drill/status', 200],
    ['/api/session', 405],
  ]) {
    const response = await fetch(origin + path)
    assert.equal(response.status, status)
    assert.ok(response.headers.get('x-request-id'))
  }
  assert.deepEqual(await (await fetch(`${origin}/api/drill/status`)).json(), { ai: false })
  assert.equal(
    (
      await fetch(`${origin}/api/drill/status`, {
        headers: { Origin: 'https://untrusted.example' },
      })
    ).status,
    403,
  )
  for (const [body, status] of [
    ['[', 400],
    ['{}', 503],
    [JSON.stringify({ text: 'x'.repeat(1024 * 1024) }), 413],
  ]) {
    const response = await fetch(`${origin}/api/session`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body,
    })
    assert.equal(response.status, status)
    assert.equal((await response.json()).requestId, response.headers.get('x-request-id'))
  }
  // Every paid route has the same no-key fallback, including the formerly proxied dev planner.
  for (const route of ['drill', 'session', 'interview', 'plan', 'plan/next']) {
    assert.equal(
      (
        await fetch(`${origin}/api/${route}`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: '{}',
        })
      ).status,
      503,
    )
  }
}
const packaged = await start(['dist-api/server.mjs'])
try {
  await boundaries(packaged.origin)
  assert.equal((await fetch(`${packaged.origin}/healthz`)).status, 200)
  const version = await (await fetch(`${packaged.origin}/version`)).json()
  assert.match(version.sha, /^[a-f\d]{40}$/i)
  assert.ok(Number.isFinite(Date.parse(version.builtAt)))
} finally {
  await stop(packaged.child)
}

const devScript = `import {createServer} from 'vite';const server=await createServer({server:{host:'127.0.0.1',port:0},logLevel:'silent'});await server.listen();console.log('http://127.0.0.1:'+server.httpServer.address().port);process.once('SIGTERM',async()=>{await server.close();process.exit(0)});`
const dev = await start(['--input-type=module', '--eval', devScript])
try {
  await boundaries(dev.origin)
} finally {
  await stop(dev.child)
}

const synthetic = `globalThis.fetch=async()=>{console.log('synthetic-start');await new Promise(r=>setTimeout(r,300));return Response.json({choices:[{message:{content:JSON.stringify({reply:'Synthetic',off_topic:false,wants_retry:false})}}]})}`
const draining = await start(
  [
    '--import',
    `data:text/javascript;base64,${Buffer.from(synthetic).toString('base64')}`,
    'dist-api/server.mjs',
  ],
  { DEEPSEEK_API_KEY: 'synthetic-only' },
)
try {
  const pending = fetch(`${draining.origin}/api/drill`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      kind: 'chat',
      question: { q: 'Q', a: 'A', keyPoints: [] },
      points: [],
      history: [],
      text: 'Synthetic',
    }),
  })
  const deadline = Date.now() + 2000
  while (!draining.output().includes('synthetic-start')) {
    assert.ok(Date.now() < deadline, 'Synthetic provider started')
    await new Promise((resolve) => setTimeout(resolve, 10))
  }
  const exited = once(draining.child, 'exit')
  draining.child.kill('SIGTERM')
  const response = await pending
  assert.equal(response.status, 200)
  assert.equal((await response.json()).reply, 'Synthetic')
  const [code] = await exited
  assert.equal(code, 0)
} finally {
  await stop(draining.child)
}
// Every reply with words in it is sent as it is written. The stand-in provider writes the first
// words, waits, then writes the rest: the first words must be out of the API long before the rest
// exist, and within our own budget for getting them there (the provider's own time is not ours).
const HOLD_MS = 500
const FIRST_WORDS_BUDGET_MS = 150
const question = { q: 'Q', a: 'A', keyPoints: ['One', 'Two'] }
const turns = {
  'drill attempt': [
    '/api/drill',
    {
      kind: 'attempt',
      question,
      attempt: 1,
      final: false,
      helped: false,
      history: [],
      answer: 'A',
    },
  ],
  'drill explanation': ['/api/drill', { kind: 'explain', question, history: [] }],
  'drill chat': ['/api/drill', { kind: 'chat', question, points: [], history: [], text: 'Why?' }],
  'study session': [
    '/api/session',
    {
      lesson: { title: 'T', intro: 'I' },
      syllabus: [{ id: 'a', title: 'A', goal: 'G' }],
      status: {},
      current: null,
      focus: null,
      history: [],
      text: '',
    },
  ],
  'mock answer': [
    '/api/interview',
    {
      kind: 'answer',
      role: 'Investment Banking',
      question,
      followUps: true,
      last: false,
      history: [],
      answer: 'A',
    },
  ],
  'mock setup': [
    '/api/interview',
    {
      kind: 'coordinator',
      message: 'Make it tougher.',
      answering: null,
      role: 'Investment Banking',
      setup: {},
      roles: ['Investment Banking'],
      topics: ['Accounting'],
      lists: { 'needs-work': 0, starred: 0, 'not-tried': 0 },
      history: [],
    },
  ],
  'mock follow-up': [
    '/api/interview',
    {
      kind: 'followup',
      role: 'Investment Banking',
      question,
      last: false,
      history: [],
      answer: 'A',
    },
  ],
  'mock assessment': [
    '/api/interview',
    {
      kind: 'summary',
      role: 'Investment Banking',
      answers: [{ q: 'Q', score: 6, takeaway: '' }],
    },
  ],
}
const streaming = await start(
  ['--import', './scripts/stand-in-provider.mjs', 'dist-api/server.mjs'],
  {
    DEEPSEEK_API_KEY: 'synthetic-only',
    STAND_IN_HOLD_MS: String(HOLD_MS),
  },
)
const firstWords = {}
try {
  for (const [name, [path, body]] of Object.entries(turns)) {
    const post = (accept) =>
      fetch(streaming.origin + path, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', ...(accept && { Accept: accept }) },
        body: JSON.stringify(body),
      })
    await (await post()).arrayBuffer() // Warm: connection set-up is not what's measured.
    const started = performance.now()
    const response = await post('application/x-ndjson')
    assert.equal(response.status, 200, name)
    assert.equal(response.headers.get('content-type'), 'application/x-ndjson', name)
    let text = ''
    let said = ''
    let done
    for await (const chunk of response.body.pipeThrough(new TextDecoderStream())) {
      text += chunk
      const lines = text.split('\n')
      text = lines.pop()
      for (const line of lines.filter(Boolean).map((line) => JSON.parse(line))) {
        if ('text' in line) {
          firstWords[name] ??= Math.round(performance.now() - started)
          said += line.text
        } else done = line.done
      }
    }
    const total = performance.now() - started
    assert.ok(
      firstWords[name] <= FIRST_WORDS_BUDGET_MS,
      `${name}: first words in ${firstWords[name]} ms`,
    )
    assert.ok(total >= HOLD_MS, `${name}: the rest was still being written`)
    // What was shown as written is what the checked reply says, and that reply is the unstreamed one.
    assert.ok(said && Object.values(done).includes(said), name)
    assert.deepEqual(done, await (await post()).json(), name)
  }
} finally {
  await stop(streaming.child)
}
console.log(
  `PASS: packaged/Vite parity, all offline routes, JSON/size/method/origin/ID boundaries, version, accepted-request SIGTERM drain, and every spoken reply streamed (first words out in ${Math.max(...Object.values(firstWords))} ms at most against a stand-in provider, limit ${FIRST_WORDS_BUDGET_MS}). Zero live provider calls.`,
)
