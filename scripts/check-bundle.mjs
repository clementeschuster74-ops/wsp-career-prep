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
  return {
    initialGzip: gzip(files),
    allGzip: gzip(Object.values(manifest).map((item) => item.file)),
    initialFiles: js(files).sort(),
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const manifest = JSON.parse(readFileSync('dist/.vite/manifest.json', 'utf8'))
  const sizes = bundleSizes(manifest, (file) => readFileSync(resolve('dist', file)))
  // Gzip bytes measured by `npm run build` on 2026-11-10 (the old Wave0 initial baseline, 911,956,
  // let the first load triple unnoticed). A build more than 5% over either fails; rebaseline only
  // for an intended growth, with the new measurement.
  const baseline = { initialGzip: 293478, allGzip: 1173634 }
  console.log(
    JSON.stringify({
      ...sizes,
      baseline,
      initialTarget: 450000,
      targetMet: sizes.initialGzip <= 450000,
    }),
  )
  for (const key of Object.keys(baseline))
    assert(
      sizes[key] <= Math.floor(baseline[key] * 1.05),
      `${key} exceeds the baseline by more than 5%`,
    )
}
