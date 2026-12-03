import { readFileSync } from 'node:fs'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { RESUME_FILES } from './prefetchModules'

// A fresh copy each test: yielding lasts for the visit.
let prefetchModules: () => Promise<void>, yieldPrefetch: () => void
beforeEach(async () => {
  vi.resetModules()
  ;({ prefetchModules, yieldPrefetch } = await import('./prefetchModules'))
})

afterEach(() => {
  connect()
  vi.unstubAllGlobals()
  localStorage.clear()
  document.body.replaceChildren()
})

// Where a Resume Builder file is in the repo: the adapter beside the packaged app, the rest in it.
const packaged = (file: string) =>
  `resume-builder/${file.startsWith('embedded.') ? '' : 'app/'}${file}`

// Everything the packaged Resume Builder page loads before it is ready: its stylesheets, preloaded
// font and module scripts, and every module those import, followed from file to file. An import()
// that isn't awaited is left out: those load on use (the 433 kB rich-text bundle), not at startup.
function startupFiles() {
  const found = new Set(
    [
      ...readFileSync(packaged('index.html'), 'utf8').matchAll(
        /<(?:link rel="(?:stylesheet|preload)" href|script type="module" src)="([^"]+)"/g,
      ),
    ].map((m) => m[1]),
  )
  for (const file of found)
    if (/\.m?js$/.test(file))
      for (const m of readFileSync(packaged(file), 'utf8').matchAll(
        /^(?:import|export)\b[^'"\n]*?\bfrom\s*["']\.\/([^"']+)["']|^import\s*["']\.\/([^"']+)["']|\bawait import\(["']\.\/([^"']+)["']\)/gm,
      ))
        found.add(m[1] ?? m[2] ?? m[3])
  return [...found]
}

it("lists every file the Resume Builder's page loads at startup, and only files that exist", () => {
  const startup = startupFiles()
  expect(startup.length).toBeGreaterThan(25) // the crawl found the page's modules
  expect(startup.filter((file) => !RESUME_FILES.includes(file))).toEqual([])
  for (const file of RESUME_FILES)
    if (!file.startsWith('../fonts/')) expect(() => readFileSync(packaged(file))).not.toThrow()
})

// A browser that vouches for the connection (Chromium's navigator.connection).
const connect = (connection?: object) =>
  connection
    ? Object.defineProperty(navigator, 'connection', { value: connection, configurable: true })
    : Reflect.deleteProperty(navigator, 'connection')
const FILES = ['../coach/embedded.js', '../coach/embedded.css', ...RESUME_FILES].map(
  (file) => `${location.origin}/resume-builder/${file}`,
)
const COACH = `${location.origin}/coach/?view=coach`
const marks = () => Object.keys(localStorage).filter((key) => key.endsWith('-prefetched'))

it('fetches the files, and the Coach page in a scriptless frame, once a day and only when it worked', async () => {
  connect({ effectiveType: '4g' })
  let status = 503 // the workspace is still starting
  const fetched: string[] = []
  vi.stubGlobal('fetch', (url: string) => {
    fetched.push(url)
    return Promise.resolve(new Response('x', { status }))
  })
  // The browser's record of the frame's request.
  vi.spyOn(performance, 'getEntriesByName').mockImplementation((name) =>
    name === COACH ? [{ responseStatus: status } as PerformanceResourceTiming] : [],
  )
  await prefetchModules()
  expect(fetched).toEqual(FILES)
  document.querySelector('iframe')!.dispatchEvent(new Event('load')) // an error page loads too
  expect(marks()).toEqual([]) // nothing is done, so the next visit tries again
  status = 200
  fetched.length = 0
  await prefetchModules()
  expect(fetched).toEqual(FILES)
  const frame = document.querySelector('iframe')!
  expect(frame.getAttribute('src')).toBe(COACH)
  expect(frame.getAttribute('sandbox')).toBe('') // No script of the Coach runs until it is opened.
  expect(frame.hidden).toBe(true)
  frame.dispatchEvent(new Event('load'))
  expect(document.querySelector('iframe')).toBeNull()
  // Done for today.
  fetched.length = 0
  await prefetchModules()
  expect(fetched).toEqual([])
  expect(document.querySelector('iframe')).toBeNull()
  // A mark from a clock since set back doesn't switch it off for good.
  localStorage.setItem('module-files-prefetched', String(Date.now() + 2 * 24 * 60 * 60 * 1000))
  await prefetchModules()
  expect(fetched).toEqual(FILES)
})

it('leaves alone a connection the browser calls metered or slow, or says nothing about, and a visit that already opened a module', async () => {
  const fetch = vi.fn(() => Promise.resolve(new Response('x')))
  vi.stubGlobal('fetch', fetch)
  for (const connection of [
    { effectiveType: '4g', saveData: true },
    { effectiveType: '3g' },
    undefined,
  ]) {
    connect(connection)
    await prefetchModules()
  }
  connect({ effectiveType: '4g' })
  yieldPrefetch() // a module was opened first
  await prefetchModules()
  expect(fetch).not.toHaveBeenCalled()
  expect(document.querySelector('iframe')).toBeNull()
})

it('yields the connection to a module being opened', async () => {
  connect({ effectiveType: '4g' })
  const fetch = vi.fn(() => {
    yieldPrefetch() // opened while the first file is on its way
    return Promise.resolve(new Response('x'))
  })
  vi.stubGlobal('fetch', fetch)
  await prefetchModules()
  expect(fetch).toHaveBeenCalledTimes(1)
  expect(document.querySelector('iframe')).toBeNull() // the Coach page's download is dropped
  expect(marks()).toEqual([]) // unfinished, so the next visit tries again
})
