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
    ['/api/voice/status', 200],
    ['/api/session', 405],
  ]) {
    const response = await fetch(origin + path)
    assert.equal(response.status, status)
    assert.ok(response.headers.get('x-request-id'))
  }
  assert.deepEqual(await (await fetch(`${origin}/api/drill/status`)).json(), { ai: false })
  assert.deepEqual(await (await fetch(`${origin}/api/voice/status`)).json(), { voice: false })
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
  for (const route of ['drill', 'session', 'interview', 'plan', 'plan/next', 'voice']) {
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
console.log(
  'PASS: packaged/Vite parity, all offline routes, JSON/size/method/origin/ID boundaries, version and accepted-request SIGTERM drain. Zero live provider calls.',
)
