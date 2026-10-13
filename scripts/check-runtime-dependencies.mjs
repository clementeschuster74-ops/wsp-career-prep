// Verify the deployment dependency boundary in an isolated, disposable directory.
// Uses cached locked packages and synthetic providers; never reads provider keys.
import assert from 'node:assert/strict'
import { cp, mkdir, mkdtemp, readFile, readdir, rm, lstat } from 'node:fs/promises'
import { execFileSync, spawn } from 'node:child_process'
import { once } from 'node:events'
import { createServer } from 'node:net'
import { dirname, resolve } from 'node:path'
import { homedir, tmpdir } from 'node:os'
import { fileURLToPath } from 'node:url'

const root = fileURLToPath(new URL('../', import.meta.url))
const stage = await mkdtemp(resolve(tmpdir(), 'wsp-runtime-dependencies-'))
const env = { PATH: process.env.PATH, HOME: homedir() }
async function bytes(path) {
  const entry = await lstat(path)
  if (entry.isSymbolicLink()) return 0
  if (!entry.isDirectory()) return entry.size
  return (
    await Promise.all((await readdir(path)).map((name) => bytes(resolve(path, name))))
  ).reduce((a, b) => a + b, 0)
}
let api
try {
  for (let parent = dirname(stage); ; parent = dirname(parent)) {
    assert(
      !(await readdir(parent)).includes('node_modules'),
      'Test must not resolve ancestor dependencies',
    )
    if (parent === dirname(parent)) break
  }
  await cp(resolve(root, 'runtime/coach'), resolve(stage, 'runtime/coach'), {
    recursive: true,
    filter: (path) => !/(?:^|\/)(?:node_modules|dist|tmp)(?:\/|$)/.test(path),
  })
  await mkdir(resolve(stage, 'runtime/coach/dist'), { recursive: true })
  await cp(resolve(root, 'coach/index.html'), resolve(stage, 'runtime/coach/dist/index.html'))
  await mkdir(resolve(stage, 'coach'))
  await cp(resolve(root, 'coach/book-authority.json'), resolve(stage, 'coach/book-authority.json'))
  process.stdout.write(
    execFileSync(process.execPath, ['runtime/coach/scripts/check-small-instance.mjs'], {
      cwd: stage,
      env,
      encoding: 'utf8',
      timeout: 60000,
    }),
  )
  console.log('Coach passed without any node_modules directory.')

  for (const file of ['package.json', 'package-lock.json'])
    await cp(resolve(root, file), resolve(stage, file))
  process.stdout.write(
    execFileSync('npm', ['ci', '--omit=dev', '--offline', '--no-audit', '--no-fund'], {
      cwd: stage,
      env,
      encoding: 'utf8',
      timeout: 120000,
    }),
  )
  assert.equal(
    await readFile(resolve(stage, 'package-lock.json'), 'utf8'),
    await readFile(resolve(root, 'package-lock.json'), 'utf8'),
  )
  for (const absent of ['typescript', 'vitest', 'jsdom', '@testing-library/react']) {
    await assert.rejects(
      lstat(resolve(stage, 'node_modules', absent, 'package.json')),
      { code: 'ENOENT' },
      absent,
    )
  }
  await cp(resolve(root, 'dist-api'), resolve(stage, 'dist-api'), { recursive: true })
  // Intercept all outbound calls in the child. DeepSeek answers with the smallest reply that fits the
  // JSON Schema at the end of the system prompt (server/deepseek.ts askDeepSeekJson).
  const fakeProviders = `const fill = s => s.type === 'object' ? Object.fromEntries((s.required ?? []).map(k => [k, fill(s.properties[k])]))
    : s.type === 'array' ? [] : s.type === 'boolean' ? false : s.enum ? s.enum.at(-1) : 'Synthetic dependency check.';
  globalThis.fetch = async (input, init) => {
    const url = new URL(input instanceof Request ? input.url : input);
    if (url.hostname === 'api.deepseek.com') {
      const system = JSON.parse(init.body).messages[0].content;
      const content = JSON.stringify(fill(JSON.parse(system.slice(system.lastIndexOf('\\n') + 1))));
      return Response.json({ choices: [{ message: { content } }] });
    }
    if (url.hostname === 'api.elevenlabs.io') return new Response(new ReadableStream({start(controller){
      controller.enqueue(new TextEncoder().encode('ID3')); controller.enqueue(new TextEncoder().encode('synthetic audio')); controller.close();
    }}), {headers:{'Content-Type':'audio/mpeg'}});
    throw new Error('Unexpected outbound request in dependency check');
  };`
  const probe = createServer().listen(0, '127.0.0.1')
  await once(probe, 'listening')
  const port = probe.address().port
  await new Promise((resolve) => probe.close(resolve))
  const origin = `http://127.0.0.1:${port}`
  api = spawn(
    process.execPath,
    [
      '--import',
      `data:text/javascript;base64,${Buffer.from(fakeProviders).toString('base64')}`,
      'dist-api/server.mjs',
    ],
    {
      cwd: stage,
      env: {
        ...env,
        PORT: String(port),
        DEEPSEEK_API_KEY: 'synthetic-only',
        ELEVENLABS_API_KEY: 'synthetic-only',
        ELEVENLABS_VOICE_ID: 'synthetic',
      },
      stdio: ['ignore', 'pipe', 'pipe'],
    },
  )
  let output = '',
    errors = ''
  api.stdout.on('data', (value) => {
    output += value
  })
  api.stderr.on('data', (value) => {
    errors += value
  })
  for (let attempt = 0; attempt < 100 && !output.includes('Interview API:'); attempt++) {
    assert.equal(api.exitCode, null, errors)
    await new Promise((resolve) => setTimeout(resolve, 50))
  }
  assert.match(output, /Interview API:/)
  for (const route of ['/healthz', '/api/drill/status', '/api/voice/status'])
    assert.equal((await fetch(origin + route)).status, 200, route)
  const question = {
    q: 'Synthetic question?',
    a: 'Synthetic answer.',
    keyPoints: ['Synthetic point.'],
  }
  for (const [route, payload] of [
    ['/api/drill', { kind: 'chat', question, points: [], history: [], text: 'Synthetic.' }],
    [
      '/api/session',
      {
        lesson: { title: 'Synthetic lesson', intro: '' },
        syllabus: [],
        status: {},
        current: null,
        focus: null,
        history: [],
        text: '',
      },
    ],
    ['/api/interview', { kind: 'summary', role: 'Investment Banking', answers: [] }],
  ]) {
    const response = await fetch(origin + route, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Origin: origin },
      body: JSON.stringify(payload),
    })
    assert.equal(response.status, 200, route + ': ' + errors)
    assert.match(await response.text(), /Synthetic dependency check\./)
  }
  const voice = await fetch(origin + '/api/voice', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Origin: origin },
    body: JSON.stringify({ text: 'Synthetic voice.' }),
  })
  assert.equal(voice.status, 200)
  assert.equal(voice.headers.get('content-type'), 'audio/mpeg')
  assert.equal(await voice.text(), 'ID3synthetic audio')
  assert.equal(
    (await fetch(origin + '/healthz', { headers: { Origin: 'https://foreign.example' } })).status,
    403,
  )
  assert.equal((await fetch(origin + '/missing')).status, 404)
  console.log(
    'Production-only API health, DeepSeek-backed Study/drill/mock, streamed voice and origin guard passed with synthetic providers.',
  )
  console.log(
    JSON.stringify({
      rootDependencyBytesBefore: await bytes(resolve(root, 'node_modules')),
      rootDependencyBytesAfter: await bytes(resolve(stage, 'node_modules')),
    }),
  )
} finally {
  if (api && api.exitCode === null) {
    api.kill('SIGTERM')
    await once(api, 'exit')
  }
  await rm(stage, { recursive: true, force: true })
}
