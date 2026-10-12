import { ownerFetch } from './ownerFetch'

// Preserve each route's existing deadline and null fallback; validation happens before any caller
// can use or save the reply. Cancellation includes response-body reads, not just response headers.
export async function aiPost<T>(
  path: string,
  body: unknown,
  ms: number,
  valid: (value: unknown) => boolean,
  signal?: AbortSignal,
): Promise<T | null> {
  const abort = new AbortController()
  const cancel = () => abort.abort()
  const timer = setTimeout(cancel, ms)
  signal?.addEventListener('abort', cancel, { once: true })
  if (signal?.aborted) cancel()
  try {
    const response = await ownerFetch(path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      signal: abort.signal,
    })
    if (!response.ok || abort.signal.aborted) return null
    const reply: unknown = await response.json()
    return !abort.signal.aborted && valid(reply) ? (reply as T) : null
  } catch {
    return null
  } finally {
    clearTimeout(timer)
    signal?.removeEventListener('abort', cancel)
  }
}
