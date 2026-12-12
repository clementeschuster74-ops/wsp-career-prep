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
  const named = (name) => Object.keys(manifest).find((key) => manifest[key].name === name)
  const js = (names) => [...new Set(names)].filter((name) => name.endsWith('.js'))
  const gzip = (names) =>
    js(names).reduce((total, name) => total + gzipSync(read(name), { level: 9 }).length, 0)
  // The first file to run, which only decides what to ask for (src/boot.ts).
  visit('index.html')
  const boot = [...files]
  // The log-in's file and what it imports: the page asks for them beside the entry on every visit.
  if (named('login')) visit(named('login'))
  const initial = [...files]
  // The app's own file and what it imports, asked for by the entry or as the log-in starts.
  if (named('app')) visit(named('app'))
  const start = [...files]
  // Home, the page most visits land on, which starts loading with them (lib/landing).
  if (manifest[HOME]) visit(HOME)
  return {
    bootGzip: gzip(boot),
    initialGzip: gzip(initial),
    startGzip: gzip(start),
    homeGzip: gzip(files),
    homeFiles: js(files).length,
    allGzip: gzip(Object.values(manifest).map((item) => item.file)),
    initialFiles: js(initial).sort(),
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const manifest = JSON.parse(readFileSync('dist/.vite/manifest.json', 'utf8'))
  const sizes = bundleSizes(manifest, (file) => readFileSync(resolve('dist', file)))
  // Gzip bytes measured by `npm run build` on 2026-12-04. The initial files are what the log-in
  // screen needs (the first file to run, the log-in's and React); the start files add the app,
  // which is its own file fetched alongside (the two were one, 293,478); the Home files add what Home needs to show (the questions without their
  // wording among them; with it they were 389,534). The target for the Home files is 150,000.
  // A build more than 5% over any of them fails; rebaseline only for an intended growth, with the
  // new measurement.
  // The first file to run decides what to ask for and waits for nothing: were React or the log-in
  // among its imports, a visit that goes straight in would ask for the app a round trip later.
  assert(sizes.bootGzip <= 8000, 'The first file to run (src/boot.ts) is over 8,000 bytes')
  assert(sizes.initialGzip > sizes.bootGzip, 'Missing the log-in chunk')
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
  // A browser makes six requests at a time, and each costs a round trip: past these few, Home's
  // files queue and the last arrives after everything else (vite.config.ts, 'homeShared'). A new
  // small file Home shares with another page belongs in one of the files it already asks for.
  assert(sizes.homeFiles <= 14, `Home needs ${sizes.homeFiles} files, over 14`)
  const baseline = { initialGzip: 104173, startGzip: 174727, homeGzip: 252385, allGzip: 1149970 }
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
