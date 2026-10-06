import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';

const environment = { ...process.env, PORT: '0' };
for (const key of ['ANTHROPIC_API_KEY', 'ELEVENLABS_API_KEY', 'ELEVENLABS_VOICE_ID']) delete environment[key];
const child = spawn(process.execPath, ['dist-api/server.mjs'], { env: environment, stdio: ['ignore', 'pipe', 'inherit'] });
try {
  const timer = setTimeout(() => child.kill(), 15000);
  const [output] = await once(child.stdout, 'data');
  clearTimeout(timer);
  const origin = output.toString().match(/http:\/\/127\.0\.0\.1:\d+/)?.[0];
  assert.ok(origin, 'API listener started');
  assert.equal((await fetch(`${origin}/healthz`)).status, 200);
  assert.deepEqual(await (await fetch(`${origin}/api/drill/status`)).json(), { ai: false });
  assert.deepEqual(await (await fetch(`${origin}/api/voice/status`)).json(), { voice: false });
  assert.equal((await fetch(`${origin}/api/drill/status`, { headers: { Origin: 'https://untrusted.example' } })).status, 403);
  assert.equal((await fetch(`${origin}/api/session`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '[' })).status, 400);
  assert.equal((await fetch(`${origin}/api/session`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' })).status, 503);
  assert.equal((await fetch(`${origin}/api/session`)).status, 405);
  console.log('PASS: existing interview API routes, honest offline status, JSON/method/origin boundaries. No provider request.');
} finally { child.kill(); }
