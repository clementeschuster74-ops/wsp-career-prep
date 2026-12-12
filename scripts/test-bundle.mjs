import assert from 'node:assert/strict'
import { test } from 'node:test'
import { gzipSync } from 'node:zlib'
import { bundleSizes, closure } from './check-bundle.mjs'

test('counts shared and cyclic static imports once and excludes deferred code from initial bytes', () => {
  const manifest = {
    'index.html': {
      file: 'entry.js',
      isEntry: true,
      dynamicImports: ['shared', 'lazy'],
    },
    shared: { file: 'shared.js', name: 'login', imports: ['index.html'] },
    lazy: { file: 'lazy.js', imports: ['shared'] },
    shell: { file: 'app.js', name: 'app', imports: ['shared', 'shellPart'] },
    shellPart: { file: 'part.js' },
    'src/components/home/Home.tsx': { file: 'home.js', imports: ['shell', 'lazy'] },
    image: { file: 'logo.svg' },
  }
  const files = {
    'entry.js': 'entry',
    'shared.js': 'shared',
    'lazy.js': 'lazy',
    'app.js': 'app',
    'part.js': 'part',
    'home.js': 'home',
  }
  const bytes = (names) =>
    names.reduce((sum, name) => sum + gzipSync(files[name], { level: 9 }).length, 0)
  const sizes = bundleSizes(manifest, (name) => Buffer.from(files[name]))
  assert.equal(sizes.bootGzip, bytes(['entry.js']))
  assert.equal(sizes.initialGzip, bytes(['entry.js', 'shared.js']))
  assert.equal(sizes.startGzip, bytes(['entry.js', 'shared.js', 'app.js', 'part.js']))
  assert.equal(sizes.homeGzip, bytes(Object.keys(files)))
  assert.equal(sizes.homeFiles, 6)
  assert.deepEqual([...closure(manifest, 'lazy')].sort(), ['entry.js', 'lazy.js', 'shared.js'])
  assert.equal(sizes.allGzip, bytes(Object.keys(files)))
  assert.throws(() =>
    bundleSizes({ 'index.html': { file: 'entry.js', isEntry: true, imports: ['missing'] } }, () =>
      Buffer.from('x'),
    ),
  )
})
