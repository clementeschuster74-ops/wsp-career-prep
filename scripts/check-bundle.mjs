import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { gzipSync } from 'node:zlib'

const HOME = 'src/components/home/Home.tsx'
// Pages that show without the question list: they must not import the file that holds it.
const LIGHT = [
  'src/components/applications/Applications.tsx',
  'src/components/session/SessionView.tsx',
]

// The files a page needs before it can run: its own and every static import's.
export function closure(manifest, key, files = new Set()) {
  if (files.has(manifest[key].file)) return files
  files.add(manifest[key].file)
  for (const imported of manifest[key].imports ?? []) closure(manifest, imported, files)
  return files
}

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
  const start = [...files]
  // Home, the page most visits land on, which starts loading with them (lib/landing).
  if (manifest[HOME]) visit(HOME)
  return {
    initialGzip: gzip(initial),
    startGzip: gzip(start),
    homeGzip: gzip(files),
    allGzip: gzip(Object.values(manifest).map((item) => item.file)),
    initialFiles: js(initial).sort(),
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const manifest = JSON.parse(readFileSync('dist/.vite/manifest.json', 'utf8'))
  const sizes = bundleSizes(manifest, (file) => readFileSync(resolve('dist', file)))
  // Gzip bytes measured by `npm run build` on 2026-12-04. The initial files are what the log-in
  // screen needs; the start files add the app, which is its own file fetched alongside (the two
  // were one, 293,478); the Home files add what Home needs to show (the questions without their
  // wording among them; with it they were 389,534). The target for the Home files is 150,000.
  // A build more than 5% over any of them fails; rebaseline only for an intended growth, with the
  // new measurement.
  assert(sizes.startGzip > sizes.initialGzip, 'Missing the app chunk')
  assert(sizes.homeGzip > sizes.startGzip, 'Missing the Home page')
  const data = Object.values(manifest).find((item) => item.name === 'questionIndex')?.file
  assert(data, 'Missing the question data chunk')
  for (const page of LIGHT)
    assert(!closure(manifest, page).has(data), `${page} waits for the question data`)
  // Home counts and orders questions without their wording, most of the list's bytes.
  const wording = Object.values(manifest).find((item) => item.name === 'questionText')?.file
  assert(wording, 'Missing the question wording chunk')
  assert(!closure(manifest, HOME).has(wording), 'Home waits for the question wording')
  const baseline = { initialGzip: 103444, startGzip: 222250, homeGzip: 316544, allGzip: 1158656 }
  console.log(
    JSON.stringify({
      ...sizes,
      baseline,
      homeTarget: 150000,
      targetMet: sizes.homeGzip <= 150000,
    }),
  )
  for (const key of Object.keys(baseline))
    assert(
      sizes[key] <= Math.floor(baseline[key] * 1.05),
      `${key} exceeds the baseline by more than 5%`,
    )
}
