import { afterEach, beforeEach, expect, test, vi } from 'vitest'

type Options = { onUncaughtError: (error: unknown) => void } | undefined
const roots = vi.hoisted(() => [] as Options[])
vi.mock('react-dom/client', () => ({
  createRoot: (_: unknown, options: Options) => (roots.push(options), { render() {} }),
}))
vi.mock('./App.tsx', () => ({ default: () => null }))
vi.mock('@/components/Welcome', () => ({ Welcome: () => null }))

const reload = vi.fn()

// One page load of a production build: a fresh module, its handler and a chunk failure it saw.
async function load() {
  vi.resetModules()
  await import('./main')
  const chunk = new TypeError('Failed to fetch dynamically imported module')
  window.dispatchEvent(
    Object.assign(new Event('vite:preloadError', { cancelable: true }), { payload: chunk }),
  )
  return { handle: roots.at(-1)!.onUncaughtError, chunk }
}

beforeEach(() => {
  vi.stubEnv('DEV', false)
  vi.stubGlobal('location', { reload })
  vi.stubGlobal('reportError', vi.fn())
  sessionStorage.clear()
})
afterEach(() => {
  vi.unstubAllEnvs()
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  reload.mockClear()
})

test('a page file that fails to load reloads once per build', async () => {
  const first = await load()
  first.handle(first.chunk)
  expect(reload).toHaveBeenCalledTimes(1)
  expect(sessionStorage.getItem('chunk-reload')).toMatch(/^\S+\/src\/lib\/reloadOnce\.ts$/) // A file of this build.
  const again = await load()
  again.handle(again.chunk)
  expect(reload).toHaveBeenCalledTimes(1)
  expect(reportError).toHaveBeenCalledWith(again.chunk)
})

test('builds served in turn during a deploy stop once each has reloaded', async () => {
  sessionStorage.setItem('chunk-reload', 'https://career.example/assets/index-other.js')
  let page = await load()
  page.handle(page.chunk)
  expect(reload).toHaveBeenCalledTimes(1)
  expect(sessionStorage.getItem('chunk-reload')).toMatch(
    /^https:\/\/career\.example\/assets\/index-other\.js \S+\/src\/lib\/reloadOnce\.ts$/,
  )
  page = await load()
  page.handle(page.chunk)
  expect(reload).toHaveBeenCalledTimes(1)
})

test('other errors, after a handled page-file failure too, never reload or write storage', async () => {
  const page = await load()
  page.handle(new Error('render bug'))
  page.handle('not an object')
  expect(reload).not.toHaveBeenCalled()
  expect(sessionStorage.length).toBe(0)
})

test('blocked storage never reloads', async () => {
  vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
    throw new DOMException('blocked', 'SecurityError')
  })
  const page = await load()
  page.handle(page.chunk)
  expect(reload).not.toHaveBeenCalled()
})

test('development keeps React’s default error handling', async () => {
  vi.stubEnv('DEV', true)
  vi.resetModules()
  await import('./main')
  expect(roots.at(-1)).toBeUndefined()
})
