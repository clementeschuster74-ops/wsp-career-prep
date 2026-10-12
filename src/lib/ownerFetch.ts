// Only the workspace gateway receives the optional local owner credential. A redirect must not
// carry it to another origin; body, signals, and ordinary headers retain their native semantics.
const PAID =
  /^\/(?:api\/(?:drill|session|interview|plan(?:\/next)?|voice(?:\/transcribe)?|coach|coach-run\/(?:start|step)|docs\/coach|chat-title|quality-review|tailor|proposals|intake-proposals|ai\/connection|import|job-watch)|coach-api\/(?:coach(?:\/(?:title|note-cleanup|passage-summary))?|study-playlists\/generate|live\/(?:session|delegate)))$/

export function ownerFetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response> {
  const url = new URL(input instanceof Request ? input.url : String(input), location.href)
  const method = init?.method ?? (input instanceof Request ? input.method : 'GET')
  if (
    url.origin === location.origin &&
    method.toUpperCase() === 'POST' &&
    PAID.test(url.pathname)
  ) {
    try {
      const key = localStorage.getItem('wsp-owner-key')
      if (key) {
        const headers = new Headers(
          init?.headers ?? (input instanceof Request ? input.headers : undefined),
        )
        headers.set('X-WSP-Owner', key)
        init = { ...init, headers, redirect: 'error' }
      }
    } catch {
      /* Blocked storage or an invalid header leaves ordinary access available. */
    }
  }
  return fetch(input, init)
}
