import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';

const child = spawn(process.execPath, ['scripts/serve-dist.mjs', '--port', '0'], {
  cwd: new URL('../', import.meta.url),
  // A synthetic key enables corpus validation, but no request calls a provider.
  env: { PATH: process.env.PATH, DEEPSEEK_API_KEY: 'synthetic-memory-check' },
  stdio: ['ignore', 'pipe', 'pipe'],
});
let output = '', errors = '';
child.stdout.on('data', bytes => { output += bytes; });
child.stderr.on('data', bytes => { errors += bytes; });
try {
  let origin;
  for (let attempt = 0; attempt < 100; attempt++) {
    assert.equal(child.exitCode, null, errors);
    origin = output.match(/http:\/\/127\.0\.0\.1:\d+/)?.[0];
    if (origin) break;
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  assert(origin, 'Coach must start with its question corpus available');
  const listing = await fetch(`${origin}/api/books`);
  assert.equal(listing.status, 200);
  assert.deepEqual((await listing.json()).books, [], 'Books must not be loaded on the 512 MB release');
  const config = await fetch(`${origin}/coach-config.js`);
  assert.equal(config.status, 200);
  assert.match(await config.text(), /"endpoint":"\/api\/coach"/);
  console.log('Books absent; Coach and validated question retrieval remain available. No provider calls.');
} finally {
  if (child.exitCode === null) { child.kill('SIGTERM'); await once(child, 'exit'); }
}
