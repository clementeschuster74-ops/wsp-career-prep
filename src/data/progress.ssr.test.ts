/// <reference types="node" />
import { spawnSync } from 'node:child_process'

test('SSR can query empty progress without browser globals or side effects', () => {
  // A separate Node process avoids the normal test setup's DOM and browser mocks.
  const result = spawnSync(
    process.execPath,
    [
      '--no-experimental-global-navigator',
      '--no-experimental-webstorage',
      '--input-type=module',
      '-e',
      `
        import assert from 'node:assert/strict';
        import { createServer } from 'vite';
        const absent = () => {
          for (const name of ['window', 'document', 'navigator', 'localStorage'])
            assert.equal(typeof globalThis[name], 'undefined', name);
        };
        absent();
        const server = await createServer({
          root: process.cwd(), configFile: false, envFile: false, logLevel: 'error', appType: 'custom',
          resolve: { alias: { '@': process.cwd() + '/src' } },
          optimizeDeps: { noDiscovery: true },
          server: { middlewareMode: true, hmr: false, watch: null },
        });
        try {
          assert.equal(server.httpServer, null);
          const p = await server.ssrLoadModule('/src/data/progress.ts');
          const empty = {
            starred: {}, tags: {}, drills: {}, focus: {}, sessions: {}, conversations: {},
            mocks: {}, notes: {}, mine: {}, sets: {}, log: [],
          };
          assert.deepEqual(p.currentProgress(), empty);
          assert.equal(p.currentProgress(), p.currentProgress());
          assert.deepEqual(p.ownQuestions(p.currentProgress().mine), []);
          assert.equal(p.ownQuestion('my-1'), undefined);
          assert.equal(p.drillHistory('acc-statements-001'), undefined);
          assert.equal(p.noteOf('acc-statements-001'), undefined);
          assert.equal(p.conversationById('missing'), undefined);
          assert.equal(p.conversationToResume('acc-statements'), undefined);
          assert.deepEqual(p.conversationsFor(p.currentProgress(), 'acc-statements'), []);
          assert.equal(p.mockById('missing'), undefined);
          assert.deepEqual(p.mocksByDate(p.currentProgress()), []);
          assert.deepEqual(p.setsByDate(p.currentProgress()), []);
          assert.equal(p.scoreLabel(), undefined);
          assert.equal(p.lastScore(), undefined);
          assert.equal(p.scoreBandOf(), 'none');
          assert.deepEqual(p.readBackup(p.backupText()).progress, empty);
          assert.equal(p.progressWriteGuard('my-1')(), true);
          assert.deepEqual(p.currentProgress(), empty);
          absent();
        } finally {
          await server.close();
        }
      `,
    ],
    {
      cwd: process.cwd(),
      env: { PATH: process.env.PATH, HOME: process.env.HOME, TMPDIR: process.env.TMPDIR, CI: '1' },
      encoding: 'utf8',
      timeout: 15_000,
    },
  )
  expect(result.error).toBeUndefined()
  expect(result.status, result.stderr).toBe(0)
  expect(result.stdout).toBe('')
  expect(result.stderr).toBe('')
}, 20_000)
