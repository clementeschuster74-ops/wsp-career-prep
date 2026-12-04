import { track } from './analytics'
import { ownerFetch } from './ownerFetch'

// Which AI mode each call is, for the owner's usage counts.
const MODES: Record<string, string> = {
  '/api/session': 'study',
  '/api/drill': 'coach',
  '/api/interview': 'mock',
}
import { loadedQuestions, type Question, type QuestionInfo } from '@/data/questionMeta'

// Preserve each route's existing deadline and null fallback; validation happens before any caller
// can use or save the reply. Cancellation includes response-body reads, not just response headers.
// With `onText`, the reply is asked for as it is written (server/request.ts): `onText` gets what the
// interviewer or tutor has said so far, for showing only; the checked reply is still what's returned.
export async function aiPost<T>(
  path: string,
  body: unknown,
  ms: number,
  valid: (value: unknown) => boolean,
  signal?: AbortSignal,
  onText?: (soFar: string) => void,
): Promise<T | null> {
  const abort = new AbortController()
  const cancel = () => abort.abort()
  const timer = setTimeout(cancel, ms)
  signal?.addEventListener('abort', cancel, { once: true })
  if (signal?.aborted) cancel()
  // Words shown for a reply that then fails are taken back: nothing was said.
  let shown = false
  const show = (soFar: string) => {
    if (abort.signal.aborted) return
    shown = true
    onText!(soFar)
  }
  const none = () => {
    if (shown) onText!('')
    return null
  }
  try {
    const response = await ownerFetch(path, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(onText && { Accept: 'application/x-ndjson, application/json' }),
      },
      body: JSON.stringify(body),
      signal: abort.signal,
    })
    if (!response.ok || abort.signal.aborted) return null
    const reply: unknown =
      onText && response.headers?.get('content-type')?.startsWith('application/x-ndjson')
        ? await written(response, show)
        : await response.json()
    if (abort.signal.aborted || !valid(reply)) return none()
    // An answered turn counts once (the mode, never the text); a failed or cancelled one doesn't.
    if (MODES[path]) track({ name: 'ai', detail: MODES[path] })
    return reply as T
  } catch {
    return none()
  } finally {
    clearTimeout(timer)
    signal?.removeEventListener('abort', cancel)
  }
}

// Reads a reply sent as it is written, one JSON object a line: `text` adds to what has been said,
// `restart` clears it, `done` is the whole reply. Anything else (an error, a stream cut short) is no
// reply at all.
async function written(response: Response, onText: (soFar: string) => void): Promise<unknown> {
  const reader = response.body!.pipeThrough(new TextDecoderStream()).getReader()
  let buffered = ''
  let soFar = ''
  try {
    while (true) {
      const { done, value } = await reader.read()
      if (done) return undefined
      const lines = (buffered + value).split('\n')
      buffered = lines.pop()!
      for (const line of lines) {
        if (!line) continue
        const item = JSON.parse(line) as { text?: unknown; restart?: unknown; done?: unknown }
        if ('done' in item) return item.done
        if (typeof item.text === 'string') onText((soFar += item.text))
        else if (item.restart) onText((soFar = ''))
        else return undefined
      }
    }
  } finally {
    void reader.cancel().catch(() => {})
  }
}

// Calls still loading the full questions; while any are, later calls load too, so requests leave
// in the order they were made.
let loading = 0

// Runs `call` with the full question. A metadata-only question uses the full one when it has
// already loaded; otherwise it loads its ideal answer first, and the load shares the call's
// existing total deadline; a failed or late load returns null.
export function withAnswer<T>(
  x: Question | QuestionInfo,
  ms: number,
  call: (question: Question, signal?: AbortSignal) => Promise<T | null>,
  allowed?: () => boolean,
): Promise<T | null> {
  if ('a' in x) return call(x)
  const full = loading ? undefined : loadedQuestions.byId?.(x.id)
  if (full) return allowed && !allowed() ? Promise.resolve(null) : call(full)
  loading++
  const abort = new AbortController()
  let timer: ReturnType<typeof setTimeout>
  const deadline = new Promise<null>((resolve) => {
    timer = setTimeout(() => {
      abort.abort()
      resolve(null)
    }, ms)
  })
  const loaded = import('@/data/questions')
    .finally(() => loading--)
    .then(({ questionById }) => {
      if (abort.signal.aborted || (allowed && !allowed())) return null
      const question = questionById(x.id)
      return question ? call(question, abort.signal) : null
    })
    .catch(() => null)
  return Promise.race([loaded, deadline]).finally(() => clearTimeout(timer))
}
