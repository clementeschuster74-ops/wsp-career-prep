import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import { expect, test } from 'vitest'

// The service worker itself (public/sw.js), run against a stand-in server and cache.
const ORIGIN = 'https://prep.example'
const path = (key: string | { url: string }) =>
  new URL(typeof key === 'string' ? key : key.url, ORIGIN).pathname
const page = (build: string) => `<script src="/assets/index-${build}.js"></script>`
// A build's listing: its entry, which imports a file named after the build, and a picture every
// build shares.
const listing = (build: string) =>
  JSON.stringify({
    'index.html': { file: `assets/index-${build}.js`, imports: ['_part.js'] },
    '_part.js': { file: `assets/part-${build}.js`, css: [`assets/part-${build}.css`] },
    'logo.png': { file: 'assets/logo-SAMESAME.png' },
  })

function worker(
  server: Record<string, string | number | Response>,
  kept: Record<string, string> = {},
) {
  const cache = new Map(Object.entries(kept).map(([key, body]) => [key, new Response(body)]))
  const asked: string[] = []
  const told: unknown[] = []
  const state = { asked, told, cache, registered: true }
  const fetch = async (request: string | { url: string }) => {
    const found = server[path(request)]
    asked.push(path(request))
    if (found === undefined) throw new TypeError('offline')
    if (typeof found === 'number') return new Response('', { status: found })
    if (found instanceof Response) return found.clone()
    const type = found.startsWith('<') ? 'text/html' : 'text/javascript'
    return new Response(found, { headers: { 'Content-Type': type } })
  }
  const store = {
    match: async (key: string | { url: string }) => cache.get(path(key))?.clone(),
    put: async (key: string | { url: string }, response: Response) =>
      void cache.set(path(key), response),
    delete: async (key: string) => cache.delete(path(key)),
    keys: async () => [...cache.keys()].map((key) => ({ url: ORIGIN + key })),
    addAll: async (keys: string[]) => {
      const got = await Promise.all(keys.map(fetch))
      if (got.some((response) => !response.ok)) throw new TypeError('not kept')
      keys.forEach((key, i) => cache.set(path(key), got[i]))
    },
  }
  const on: Record<string, (event: unknown) => void> = {}
  runInNewContext(readFileSync('public/sw.js', 'utf8'), {
    URL,
    fetch,
    caches: { open: async () => store, delete: async () => cache.clear() },
    self: {
      location: { origin: ORIGIN },
      addEventListener: (type: string, listener: (event: unknown) => void) => (on[type] = listener),
      clients: {
        get: async () => undefined,
        matchAll: async () => [{ postMessage: (data: unknown) => told.push(data) }],
      },
      registration: { unregister: async () => (state.registered = false) },
    },
  })
  // One request: the worker's answer (undefined where it leaves the request alone), once all it
  // started for the request is done.
  const ask = async (url: string, mode = 'cors', method = 'GET') => {
    let answer: Promise<Response> | undefined
    const work: Promise<unknown>[] = []
    on.fetch({
      request: { url: ORIGIN + url, method, mode },
      respondWith: (response: Promise<Response>) => (answer = response),
      waitUntil: (promise: Promise<unknown>) => work.push(promise),
    })
    const response = await answer?.catch(() => undefined)
    while (work.length) await work.shift()
    return response
  }
  const text = async (key: string) => cache.get(key)?.clone().text()
  return Object.assign(state, { ask, text, on })
}

const kept = {
  '/': page('BUILD_A_'),
  '/assets/index-BUILD_A_.js': 'a',
  '/assets/logo-SAMESAME.png': 'logo',
}
const files = (build: string) => ({
  '/.vite/manifest.json': listing(build),
  [`/assets/index-${build}.js`]: 'index',
  [`/assets/part-${build}.js`]: 'part',
  [`/assets/part-${build}.css`]: 'styles',
  '/assets/logo-SAMESAME.png': 'logo',
})
const buildB = { '/home': page('BUILD_B_'), '/': page('BUILD_B_'), ...files('BUILD_B_') }

test('a visit opens from the kept build, and a new build replaces it whole or not at all', async () => {
  const w = worker(buildB, kept)
  expect(await (await w.ask('/home', 'navigate'))?.text()).toBe(page('BUILD_A_'))
  // The new build's files were fetched (the one the page links, and what that imports, which
  // the old build never had), then its page kept, then the old file dropped. The file both
  // builds share was left as it was, and the open pages were told.
  expect(await w.text('/')).toBe(page('BUILD_B_'))
  expect([...w.cache.keys()].sort()).toEqual([
    '/',
    '/assets/index-BUILD_B_.js',
    '/assets/logo-SAMESAME.png',
    '/assets/part-BUILD_B_.css',
    '/assets/part-BUILD_B_.js',
  ])
  expect(w.asked).not.toContain('/assets/logo-SAMESAME.png')
  expect(w.told).toEqual(['updated'])
  // The same build again changes nothing and tells nobody.
  expect(await (await w.ask('/questions/ACC-1', 'navigate'))?.text()).toBe(page('BUILD_B_'))
  expect(w.told).toEqual(['updated'])

  // The same page under a new security policy is kept anew, and told, as a new build is.
  const headers = { 'Content-Type': 'text/html', 'Content-Security-Policy': "default-src 'self'" }
  const policy = worker(
    { '/home': new Response(page('BUILD_A_'), { headers }), ...files('BUILD_A_') },
    kept,
  )
  await policy.ask('/home', 'navigate')
  expect(policy.cache.get('/')?.headers.get('Content-Security-Policy')).toBe("default-src 'self'")
  expect(policy.told).toEqual(['updated'])

  // The kept build stays, whole, and nobody is told, when: a file of the new build cannot be
  // fetched; two builds are served in turn while one replaces the other (the new page, the old
  // listing); the listing fails; a host's notice stands in the page's place.
  for (const server of [
    { ...buildB, '/assets/part-BUILD_B_.js': 503 },
    { ...buildB, '/.vite/manifest.json': listing('BUILD_A_') },
    { ...buildB, '/.vite/manifest.json': 503 },
    { ...buildB, '/home': '<h1>Back soon</h1>' },
  ]) {
    const stays = worker(server, kept)
    await stays.ask('/home', 'navigate')
    expect(await stays.text('/')).toBe(page('BUILD_A_'))
    expect([...stays.cache.keys()].sort()).toEqual(Object.keys(kept).sort())
    expect(stays.told).toEqual([])
    expect(stays.registered).toBe(true)
  }

  // Offline: the kept page and files answer, and a file never kept fails as it would without a
  // worker.
  const offline = worker({}, kept)
  expect(await (await offline.ask('/home', 'navigate'))?.text()).toBe(page('BUILD_A_'))
  expect(await (await offline.ask('/assets/index-BUILD_A_.js'))?.text()).toBe('a')
  expect(await offline.ask('/assets/other-NOTKEPT_.js')).toBeUndefined()
})

test('only the app page and its built files are answered or kept', async () => {
  const w = worker({ '/': page('BUILD_A_'), ...files('BUILD_A_') })
  for (const [url, mode, method] of [
    ['/api/session', 'cors', 'GET'],
    ['/coach/', 'navigate', 'GET'],
    ['/resume-builder/', 'navigate', 'GET'],
    ['/manifest.webmanifest', 'cors', 'GET'],
    ['/home', 'navigate', 'POST'],
  ])
    expect(await w.ask(url, mode, method)).toBeUndefined()
  expect(w.asked).toEqual([])
  // A first visit's files, listed by the page: built files of this address only, with the page
  // and whatever else the page links.
  const work: Promise<unknown>[] = []
  w.on.message({
    data: [
      `${ORIGIN}/assets/logo-SAMESAME.png`,
      `${ORIGIN}/api/session`,
      'https://elsewhere.example/assets/x-AAAAAAAA.js',
      7,
    ],
    waitUntil: (promise: Promise<unknown>) => work.push(promise),
  })
  await Promise.all(work)
  expect([...w.cache.keys()].sort()).toEqual([
    '/',
    '/assets/index-BUILD_A_.js',
    '/assets/logo-SAMESAME.png',
    '/assets/part-BUILD_A_.css',
    '/assets/part-BUILD_A_.js',
  ])
  // A host that answers a missing file with a page of its own: that is not the file.
  const notice = worker(
    { '/': page('BUILD_A_'), '/assets/lazy-BUILD_A_.js': '<h1>Home</h1>' },
    kept,
  )
  expect(await (await notice.ask('/assets/lazy-BUILD_A_.js'))?.text()).toBe('<h1>Home</h1>')
  expect([...notice.cache.keys()].sort()).toEqual(Object.keys(kept).sort())
})

test('a kept page gives way: to a password prompt, to a build that replaced a file, to another site', async () => {
  // The workspace asks for its password again: the worker goes, so the browser asks from now
  // on, and the open pages are told to reload into its prompt.
  const locked = worker({ '/home': 401 }, kept)
  expect(await (await locked.ask('/home', 'navigate'))?.text()).toBe(page('BUILD_A_'))
  expect([locked.cache.size, locked.registered, locked.told]).toEqual([0, false, ['locked']])

  // A tab open across a new build asks for a file the build replaced: the kept page goes before
  // the page hears of the miss, so its one reload (lib/reloadOnce) reaches the server and keeps
  // the new build whole.
  const replaced = worker({ ...buildB, '/assets/lazy-BUILD_A_.js': 404 }, kept)
  expect((await replaced.ask('/assets/lazy-BUILD_A_.js'))?.status).toBe(404)
  expect(replaced.cache.has('/')).toBe(false)
  expect(await (await replaced.ask('/home', 'navigate'))?.text()).toBe(page('BUILD_B_'))
  expect(await replaced.text('/')).toBe(page('BUILD_B_'))
  expect(replaced.cache.has('/assets/part-BUILD_B_.js')).toBe(true)
  expect(replaced.cache.has('/assets/index-BUILD_A_.js')).toBe(false)
  // A file missing from the build that is kept takes nothing away.
  const missing = worker({ '/': page('BUILD_A_'), '/assets/lazy-BUILD_A_.js': 404 }, kept)
  await missing.ask('/assets/lazy-BUILD_A_.js')
  expect(await missing.text('/')).toBe(page('BUILD_A_'))

  // Another project now answers at this address (a local port reused), with no build listing
  // or with its own page for every address: the worker steps aside.
  for (const none of [404, '<h1>Another app</h1>']) {
    const other = worker({ '/home': '<h1>Another app</h1>', '/.vite/manifest.json': none }, kept)
    await other.ask('/home', 'navigate')
    expect([other.cache.size, other.registered, other.told]).toEqual([0, false, []])
  }
})
