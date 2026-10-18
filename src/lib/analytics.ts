// Usage for the owner's command center (resume-builder/store.py): active time on each page and
// question, and what the student did there (reveal, mark, a drill's score and which key points it
// hit, a study concept understood or shaky, an AI turn, a study session or mock interview), sent in
// small batches with this browser's random ID, its role and whether it's a phone, tablet or desktop. Never a name, note, answer, chat text or URL
// query. Off in tests, in the standalone file, with Global Privacy Control, and in the owner's own
// browser (one holding the owner key), so the owner's checks never count as a student's.

export type UsageEvent = {
  name: 'view' | 'reveal' | 'mark' | 'drill' | 'concept' | 'ai' | 'session' | 'mock'
  page?: string
  target?: string
  value?: number
  detail?: string
  // A drill's key points in order: h(it), p(artial), m(issed).
  points?: string
  // A study concept's id.
  label?: string
}

// Reports already carry this ID; the same one ties a report to that browser's usage.
const VISITOR_KEY = 'wsp-report-pseudonym'
export function visitorId() {
  try {
    const saved = localStorage.getItem(VISITOR_KEY)
    if (saved) return saved
    const id = crypto.randomUUID()
    localStorage.setItem(VISITOR_KEY, id)
    return id
  } catch {
    return crypto.randomUUID()
  }
}

// Decided on first use, so loading this module (progress.ts does, server-side too) touches nothing.
let off: boolean | undefined
function isOff() {
  if (off === undefined) {
    off =
      typeof window === 'undefined' ||
      import.meta.env.MODE === 'test' ||
      import.meta.env.MODE === 'standalone' ||
      location.protocol === 'file:' ||
      (navigator as Navigator & { globalPrivacyControl?: boolean }).globalPrivacyControl === true
    try {
      off ||= !!localStorage.getItem('wsp-owner-key')
    } catch {
      /* Blocked storage: still a student's browser. */
    }
  }
  return off
}

let session = ''
const role = () => {
  try {
    return localStorage.getItem('role') ?? 'Investment Banking' // lib/role's default.
  } catch {
    return undefined
  }
}
const queue: (UsageEvent & { id: string; page: string; at: number })[] = []
let timer = 0
let page = 'report-card'

export function track(event: UsageEvent) {
  if (isOff()) return
  queue.push({ id: crypto.randomUUID(), at: Date.now(), ...event, page: event.page ?? page })
  if (queue.length >= 50) flush()
  else if (!timer) timer = window.setTimeout(flush, 15_000)
}

// A question's events name it by its number (ACC-12), never the student's own questions.
export function trackQuestion(
  name: UsageEvent['name'],
  id: string,
  event: Omit<UsageEvent, 'name'> = {},
) {
  if (isOff()) return
  void import('@/data/questionIndex').then(({ questionById }) => {
    const target = questionById(id)?.number
    if (target && /^[A-Z]{2,3}-\d{1,4}$/.test(target) && !target.startsWith('MY-'))
      track({ name, target, ...event })
  })
}

export function flush() {
  clearTimeout(timer)
  timer = 0
  const events = queue.splice(0, 50)
  if (!events.length) return
  const now = Date.now()
  fetch('/api/events', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    credentials: 'same-origin',
    keepalive: true, // Lets a batch sent as the tab closes still arrive.
    body: JSON.stringify({
      visitor: visitorId(),
      session: (session ||= crypto.randomUUID()),
      role: role(),
      device: innerWidth < 600 ? 'phone' : innerWidth < 1024 ? 'tablet' : 'desktop',
      events: events.map(({ at, ...event }) => ({ ...event, age: now - at })),
    }),
  })
    // No database here (503) or no gateway (404): stop for this visit rather than keep sending.
    .then((response) => {
      if (response.status === 503 || response.status === 404) off = true
    })
    .catch(() => {})
  if (queue.length) flush()
}

// Active time: the page is showing and the student did something in the last two minutes.
const TICK = 5
const IDLE = 120_000
let view: { page: string; target?: string; seconds: number } | null = null
let lastInput = Date.now()
let watching = false

function endView() {
  if (view?.seconds)
    track({ name: 'view', page: view.page, target: view.target, value: view.seconds })
  view = null
}

// Called on every path change: the time on the page (or question) just left is sent, and a new
// one starts. The owner's command center itself isn't usage.
export function startView(next: string, question?: string) {
  if (isOff()) return
  endView()
  page = next
  const target =
    question && /^[A-Z]{2,3}-\d{1,4}$/.test(question) && !question.startsWith('MY-')
      ? question
      : undefined
  if (next !== 'command-center') view = { page: next, target, seconds: 0 }
  if (watching) return
  watching = true
  window.wspTrackAI = () => track({ name: 'ai', detail: 'ask' })
  for (const type of ['pointerdown', 'keydown', 'scroll', 'wheel', 'touchstart'])
    window.addEventListener(type, () => (lastInput = Date.now()), { passive: true, capture: true })
  window.setInterval(() => {
    if (!view || document.visibilityState !== 'visible' || Date.now() - lastInput > IDLE) return
    view.seconds += TICK
    if (view.seconds >= 1800) {
      const { page, target } = view
      endView()
      view = { page, target, seconds: 0 }
    }
  }, TICK * 1000)
  // Leaving the tab sends what's counted so far; coming back carries on counting.
  const leave = () => {
    if (!view) return flush()
    const { page, target } = view
    endView()
    view = { page, target, seconds: 0 }
    flush()
  }
  document.addEventListener(
    'visibilitychange',
    () => document.visibilityState === 'hidden' && leave(),
  )
  window.addEventListener('pagehide', leave)
}

// The AI Coach's Ask chat runs in its own frame (coach/embedded.js) and counts its turns here.
declare global {
  interface Window {
    wspTrackAI?: () => void
  }
}
