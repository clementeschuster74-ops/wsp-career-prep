// The app's service worker: a visit after the first opens from this browser's own copy of the
// app's page and files, online or not, and a new build replaces that copy in the background.
// Only the app's page and its built files (/assets/) are kept. The API, the embedded modules and
// anything a student writes are never stored here: drafts and progress stay where the app keeps them.
const CACHE = 'app'
const SHELL = '/'
// An app page: any address but the API's, a module's own files, and files (a name with a dot).
const PAGE = /^\/(?!(?:api|coach-api|coach|resume-builder|fonts)\/|healthz$|version$)[^.]*$/
// A built file's name and extension, around its 8-character content hash.
const BUILT = /^\/assets\/(.+)-[\w-]{8}(\.\w+)$/

self.addEventListener('install', () => self.skipWaiting())
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()))

self.addEventListener('fetch', (event) => {
  const { request } = event
  const url = new URL(request.url)
  if (request.method !== 'GET' || url.origin !== self.location.origin) return
  if (request.mode === 'navigate' && PAGE.test(url.pathname)) event.respondWith(page(event))
  else if (url.pathname.startsWith('/assets/')) event.respondWith(file(event))
})

// A first visit loaded its files before this worker was there: the page lists them (src/lib/offline.ts)
// and they are copied from the browser's cache, then the page itself is kept, so the next visit
// needs no network.
self.addEventListener('message', (event) => {
  if (!Array.isArray(event.data)) return
  const files = event.data.filter(
    (url) => typeof url === 'string' && url.startsWith(`${self.location.origin}/assets/`),
  )
  event.waitUntil(
    caches
      .open(CACHE)
      .then(async (cache) => {
        const missing = []
        for (const url of new Set(files))
          if (!(await cache.match(url, { ignoreVary: true }))) missing.push(url)
        await cache.addAll(missing)
        const kept = await cache.match(SHELL)
        if (!kept) await keep(cache, await fetch(SHELL))
      })
      .catch(() => {}),
  )
})

const html = (response) => response.headers.get('Content-Type')?.startsWith('text/html')
// A kept page is the server's when its text is, and the policy it is served under.
const same = async (kept, served) =>
  (await kept.clone().text()) === (await served.clone().text()) &&
  kept.headers.get('Content-Security-Policy') === served.headers.get('Content-Security-Policy')
// The open pages hear, and the page a visit is opening once it is there (a second at most).
const tell = async (word, opening) => {
  for (let tries = 20; opening && tries && !(await self.clients.get(opening)); tries--)
    await new Promise((done) => setTimeout(done, 50))
  for (const client of await self.clients.matchAll({ type: 'window' })) client.postMessage(word)
}

// The page: the kept copy at once, with the server's asked for behind it; the server's where
// nothing is kept.
async function page(event) {
  const cache = await caches.open(CACHE)
  const kept = await cache.match(SHELL)
  const served = fetch(event.request)
  const compared = kept?.clone()
  event.waitUntil(
    served
      .then((response) => keep(cache, response.clone(), compared, event.resultingClientId))
      .catch(() => {}),
  )
  return kept ?? served
}

// A built file never changes under its name: the kept copy, else the server's, kept from then on.
async function file(event) {
  const cache = await caches.open(CACHE)
  const kept = await cache.match(event.request, { ignoreVary: true })
  if (kept) return kept
  const response = await fetch(event.request)
  // A host that answers a missing file with its page (or its own notice) is not sending the file.
  if (response.ok && !html(response))
    event.waitUntil(cache.put(event.request, response.clone()).catch(() => {}))
  // The page asked for a file the server does not have: a tab left open across a new build. The
  // app reloads once for that (src/lib/reloadOnce.ts), and that reload must open the new build:
  // where the server's page is no longer the kept one, the kept one goes, and the reload keeps
  // the new build whole. One small request, so the page hears of the miss without a wait.
  else if (response.status === 404 || response.ok) {
    const page = await cache.match(SHELL)
    const served = page && (await fetch(SHELL).catch(() => undefined))
    if (served?.ok && html(served) && !(await same(page, served))) await cache.delete(SHELL)
  }
  return response
}

// Keeps the server's page when it is a new build's (or none is kept). The new build's files come
// first and its page last, so what is kept can open without a network at every moment: the files
// the page links, each kept file the build replaced in its new version (same name, new hash) and
// what those import are fetched, then the page is kept, then the old files go.
async function keep(cache, served, kept, opening) {
  // The workspace wants its password again. That is the browser's to ask, now and on every later
  // visit, so the worker goes and the open pages reload into the server's answer.
  if (served.status === 401) return stepAside('locked', opening)
  if (!served.ok || served.redirected || !html(served)) return
  if (kept && (await same(kept, served))) return
  const listing = await fetch('/.vite/manifest.json', { cache: 'no-cache' })
  if (listing.status >= 500) return // The server's trouble: the next visit asks again.
  // No build listing: this address serves something else now (another project on the same local
  // port). Step aside for it.
  if (!listing.ok || html(listing)) return stepAside()
  const live = await listing.text()
  const build = JSON.parse(live)
  // The page and the listing are one build's: not a host's notice in the page's place, nor two
  // builds served in turn while one replaces the other. Otherwise the next visit asks again.
  const page = await served.clone().text()
  const linked = [...page.matchAll(/"\/(assets\/[^"]+)"/g)].map((link) => link[1])
  if (!linked.length || !linked.every((file) => live.includes(`"${file}"`))) return
  const old = (await cache.keys())
    .map((key) => new URL(key.url).pathname)
    .filter((path) => path !== SHELL && !live.includes(`"${path.slice(1)}"`))
  const literal = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  const renewed = old.flatMap((path) => {
    const [, name, ext] = BUILT.exec(path) ?? []
    const files = name && new RegExp(`assets/${literal(name)}-[\\w-]{8}${literal(ext)}(?=")`, 'g')
    return (files && live.match(files)) || []
  })
  // With what each of those imports and its styles, so a file the build added or renamed is
  // there too.
  const wanted = new Set([...linked, ...renewed])
  for (const file of wanted)
    for (const chunk of Object.values(build))
      if (chunk.file === file)
        for (const more of [
          ...(chunk.imports ?? []).map((key) => build[key]?.file),
          ...(chunk.css ?? []),
        ])
          if (more) wanted.add(more)
  const missing = []
  for (const file of wanted)
    if (!(await cache.match(`/${file}`, { ignoreVary: true }))) missing.push(`/${file}`)
  await cache.addAll(missing)
  await cache.put(SHELL, served)
  await Promise.all(old.map((path) => cache.delete(path, { ignoreVary: true })))
  // The open pages hear of a new build: one nobody has touched yet reloads into it
  // (src/lib/offline.ts), the others have it on their next visit.
  if (kept) await tell('updated', opening)
}

async function stepAside(word, opening) {
  await caches.delete(CACHE)
  await self.registration.unregister()
  if (word) await tell(word, opening)
}
