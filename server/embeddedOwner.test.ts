import { expect, test, vi } from 'vitest'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'

for (const kind of ['resume', 'coach'] as const) {
  test(`${kind} iframe forwards owner only to its paid same-origin POST routes`, async () => {
    const source = readFileSync(
      kind === 'resume' ? 'resume-builder/embedded.mjs' : 'coach/embedded.js',
      'utf8',
    )
    const fetch = vi.fn(async (_input: string | Request | URL, _init?: RequestInit) => ({
      ok: true,
    }))
    const window = { fetch }
    const location = { href: 'https://workspace.test/resume/', origin: 'https://workspace.test' }
    const storage = { getItem: () => 'synthetic-owner' }
    const code =
      kind === 'resume'
        ? // Only the fetch wrapper (it ends at the first top-level brace): the rest builds DOM
          // this harness doesn't have.
          source.split('\n}\n')[0] + '\n}\n'
        : '(() => {' +
          source.slice(
            source.indexOf('  const originalFetch'),
            source.indexOf('  function closeHistory()'),
          ) +
          '})();'
    runInNewContext(code, {
      window,
      parent: window,
      localStorage: storage,
      location,
      URL,
      Headers,
      Request,
      document: { documentElement: { dataset: {} } },
    })
    const path = kind === 'resume' ? '/api/quality-review' : '/api/coach'
    await window.fetch(path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: '{}',
    })
    let call = fetch.mock.calls.at(-1) as unknown as [string | Request, RequestInit]
    expect(new Headers(call[1].headers).get('X-WSP-Owner')).toBe('synthetic-owner')
    expect(new Headers(call[1].headers).get('Content-Type')).toBe('application/json')
    expect(call[1].redirect).toBe('error')
    if (kind === 'coach') expect(String(call[0])).toBe('https://workspace.test/coach-api/coach')
    for (const input of ['https://elsewhere.test' + path, '/api/settings']) {
      await window.fetch(input, { method: 'POST' })
      call = fetch.mock.calls.at(-1) as unknown as [string | Request, RequestInit]
      expect(new Headers(call[1]?.headers).has('X-WSP-Owner')).toBe(false)
    }
    storage.getItem = () => {
      throw new Error('blocked')
    }
    await expect(window.fetch(path, { method: 'POST' })).resolves.toEqual({ ok: true })
  })
}
