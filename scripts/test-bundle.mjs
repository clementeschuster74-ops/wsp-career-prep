import assert from 'node:assert/strict'
import { test } from 'node:test'
import { gzipSync } from 'node:zlib'
import { bundleSizes } from './check-bundle.mjs'

test('counts shared and cyclic static imports once and excludes deferred code from initial bytes', () => {
  const manifest = {
    'index.html': {
      file: 'entry.js',
      isEntry: true,
      imports: ['shared'],
      dynamicImports: ['lazy'],
    },
    shared: { file: 'shared.js', imports: ['index.html'] },
    lazy: { file: 'lazy.js', imports: ['shared'] },
    shell: { file: 'app.js', name: 'app', imports: ['shared', 'shellPart'] },
    shellPart: { file: 'part.js' },
    image: { file: 'logo.svg' },
  }
  const files = {
    'entry.js': 'entry',
    'shared.js': 'shared',
    'lazy.js': 'lazy',
    'app.js': 'app',
    'part.js': 'part',
  }
  const bytes = (names) =>
    names.reduce((sum, name) => sum + gzipSync(files[name], { level: 9 }).length, 0)
  const sizes = bundleSizes(manifest, (name) => Buffer.from(files[name]))
  assert.equal(sizes.initialGzip, bytes(['entry.js', 'shared.js']))
  assert.equal(sizes.startGzip, bytes(['entry.js', 'shared.js', 'app.js', 'part.js']))
  assert.equal(sizes.allGzip, bytes(Object.keys(files)))
  assert.throws(() =>
    bundleSizes({ 'index.html': { file: 'entry.js', isEntry: true, imports: ['missing'] } }, () =>
      Buffer.from('x'),
    ),
  )
})
