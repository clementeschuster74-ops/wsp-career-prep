import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { gzipSync } from 'node:zlib'

export function bundleSizes(manifest, read) {
  const files = new Set()
  const visited = new Set()
  function visit(key) {
    if (visited.has(key)) return
    visited.add(key)
    const item = manifest[key]
    assert(item, `Missing bundle manifest entry: ${key}`)
    files.add(item.file)
    for (const imported of item.imports ?? []) visit(imported)
  }
  assert(manifest['index.html']?.isEntry, 'Missing application entry')
  visit('index.html')
  const js = (names) => [...new Set(names)].filter((name) => name.endsWith('.js'))
  const gzip = (names) =>
    js(names).reduce((total, name) => total + gzipSync(read(name), { level: 9 }).length, 0)
  const initial = [...files]
  // The app's own file and what it imports: main.tsx asks for them beside the entry on every visit.
  const app = Object.keys(manifest).find((key) => manifest[key].name === 'app')
  if (app) visit(app)
  return {
    initialGzip: gzip(initial),
    startGzip: gzip(files),
    allGzip: gzip(Object.values(manifest).map((item) => item.file)),
    initialFiles: js(initial).sort(),
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const manifest = JSON.parse(readFileSync('dist/.vite/manifest.json', 'utf8'))
  const sizes = bundleSizes(manifest, (file) => readFileSync(resolve('dist', file)))
  // Gzip bytes measured by `npm run build` on 2026-12-03. The initial files are what the log-in
  // screen needs; the start files add the app, which is its own file fetched alongside (the two
  // were one, 293,478). A build more than 5% over any of them fails; rebaseline only for an
  // intended growth, with the new measurement.
  assert(sizes.startGzip > sizes.initialGzip, 'Missing the app chunk')
  const baseline = { initialGzip: 102876, startGzip: 300923, allGzip: 1175913 }
  console.log(
    JSON.stringify({
      ...sizes,
      baseline,
      initialTarget: 450000,
      targetMet: sizes.startGzip <= 450000,
    }),
  )
  for (const key of Object.keys(baseline))
    assert(
      sizes[key] <= Math.floor(baseline[key] * 1.05),
      `${key} exceeds the baseline by more than 5%`,
    )
}
