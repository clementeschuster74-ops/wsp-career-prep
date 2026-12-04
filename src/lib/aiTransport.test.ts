import { afterEach, expect, test, vi } from 'vitest'
import { aiPost } from './aiTransport'

afterEach(() => vi.unstubAllGlobals())

// A reply sent as it is written (server/request.ts), in pieces that split lines anywhere.
const written = (...pieces: string[]) =>
  new Response(
    new ReadableStream({
      start(controller) {
        for (const piece of pieces) controller.enqueue(new TextEncoder().encode(piece))
        controller.close()
      },
    }),
    { headers: { 'Content-Type': 'application/x-ndjson' } },
  )
const valid = (value: unknown) => typeof (value as { reply?: unknown })?.reply === 'string'
const post = (onText?: (soFar: string) => void) =>
  aiPost<{ reply: string }>('/api/session', {}, 5_000, valid, undefined, onText)

test('a reply is shown as it is written, and only the checked reply is returned', async () => {
  const fetch = vi.fn(async (_url: string, _init: RequestInit) =>
    written('{"text":"Net "}\n{"te', 'xt":"income"}\n', '{"done":{"reply":"Net income"}}\n'),
  )
  vi.stubGlobal('fetch', fetch)
  const seen: string[] = []
  expect(await post((soFar) => seen.push(soFar))).toEqual({ reply: 'Net income' })
  expect(seen).toEqual(['Net ', 'Net income'])
  expect(new Headers(fetch.mock.calls[0][1].headers).get('accept')).toContain(
    'application/x-ndjson',
  )
  // A caller that doesn't show the words asks for the one whole reply.
  fetch.mockImplementation(async () => Response.json({ reply: 'Whole' }))
  expect(await post()).toEqual({ reply: 'Whole' })
  expect(new Headers(fetch.mock.calls[1][1].headers).has('accept')).toBe(false)
  // And a server that answers whole anyway is read whole.
  expect(await post(() => {})).toEqual({ reply: 'Whole' })
})

test('a rejected reply starts over; an error, a cut-off stream or a bad reply is no reply', async () => {
  const seen: string[] = []
  const show = (soFar: string) => seen.push(soFar)
  vi.stubGlobal('fetch', async () =>
    written('{"text":"First"}\n{"restart":true}\n{"text":"Second"}\n{"done":{"reply":"Second"}}\n'),
  )
  expect(await post(show)).toEqual({ reply: 'Second' })
  expect(seen).toEqual(['First', '', 'Second'])
  for (const body of [
    '{"text":"Half"}\n{"error":"ai_unavailable"}\n',
    '{"text":"Half"}\n',
    '{"text":"Half"}\n{"done":{"reply":7}}\n',
    '{"text":"Half"}\nnot json\n',
  ]) {
    vi.stubGlobal('fetch', async () => written(body))
    seen.length = 0
    expect(await post(show)).toBeNull()
    // The half that was shown is taken back.
    expect(seen).toEqual(['Half', ''])
  }
})
