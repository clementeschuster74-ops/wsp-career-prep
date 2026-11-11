import { ROLES, type Role } from '@/data/curriculum'
import { cleanName, currentLearner, graphemes, NAME_MAX, setLearner } from '@/lib/learner'
import { currentRole, setRole } from '@/lib/role'

// Usage for the owner's command center (resume-builder/store.py): active time on each page and
// question, and what the student did there (reveal, mark, a drill's score and which key points it
// hit, a study concept understood or shaky, an AI turn, a study session or mock interview), sent in
// small batches with this browser's random ID, the name the student gave, their role and whether
// it's a phone, tablet or desktop. Never a note, answer, chat text or URL query. Off in tests, in the
// standalone file, with Global Privacy Control, and in the owner's own browser (signed in to the
// command center, or holding the owner key), so the owner's checks never count as a student's.
// The reply can carry the owner's change to the student's name or role, which this browser takes.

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

// A random v4 UUID. crypto.randomUUID needs a secure page (https or localhost); over plain http
// elsewhere it's missing (tracking must never throw into the progress update that called it), but
// getRandomValues works everywhere.
export const randomId = (): string =>
  crypto.randomUUID?.() ??
  '10000000-1000-4000-8000-100000000000'.replace(/[018]/g, (c) =>
    (Number(c) ^ (crypto.getRandomValues(new Uint8Array(1))[0] & (15 >> (Number(c) / 4)))).toString(
      16,
    ),
  )

// Reports already carry this ID; the same one ties a report to that browser's usage.
const VISITOR_KEY = 'wsp-report-pseudonym'
let visitor = '' // Blocked storage keeps one ID for the whole visit.
export function visitorId() {
  try {
    visitor ||= localStorage.getItem(VISITOR_KEY) ?? ''
    if (!visitor) localStorage.setItem(VISITOR_KEY, (visitor = randomId()))
  } catch {
    visitor ||= randomId()
  }
  return visitor
}

// Set on signing in to the command center (and cleared on signing out): this is the owner's browser.
export const OWNER_FLAG = 'wsp-owner'
const stored = (key: string) => {
  try {
    return localStorage.getItem(key)
  } catch {
    return null // Blocked storage: still a student's browser.
  }
}

// Decided on first use, so loading this module (progress.ts does, server-side too) touches nothing;
// signing in as the owner stops it at once.
let off: boolean | undefined
let pausedUntil = 0
function isOff() {
  off ??=
    typeof window === 'undefined' ||
    import.meta.env.MODE === 'test' ||
    import.meta.env.MODE === 'standalone' ||
    location.protocol === 'file:' ||
    (navigator as Navigator & { globalPrivacyControl?: boolean }).globalPrivacyControl === true
  return off || !!stored(OWNER_FLAG) || !!stored('wsp-owner-key')
}

// The owner's change this browser took last (its time), so the server sends only a newer one.
const ACCOUNT_KEY = 'wsp-account-change'
let taken = '' // Blocked storage remembers it for the visit.
const lastTaken = () => stored(ACCOUNT_KEY) ?? taken
type AccountChange = { name: string | null; role: string | null; at: string }
function takeChange(change: AccountChange | undefined) {
  if (!change || typeof change.at !== 'string' || change.at <= lastTaken()) return
  const name = typeof change.name === 'string' ? cleanName(change.name) : ''
  if (name) setLearner({ name: graphemes(name).slice(0, NAME_MAX).join(''), declined: false })
  if (ROLES.includes(change.role as Role)) setRole(change.role as Role)
  taken = change.at
  try {
    localStorage.setItem(ACCOUNT_KEY, change.at)
  } catch {
    /* Blocked storage. */
  }
}

let session = ''
const queue: (UsageEvent & { id: string; page: string; at: number })[] = []
let timer = 0
let page = 'report-card'

export function track(event: UsageEvent) {
  if (isOff() || Date.now() < pausedUntil) return
  queue.push({ id: randomId(), at: Date.now(), ...event, page: event.page ?? page })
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
      session: (session ||= randomId()),
      name: currentLearner().name || undefined,
      role: currentRole(),
      device: innerWidth < 600 ? 'phone' : innerWidth < 1024 ? 'tablet' : 'desktop',
      account: lastTaken() || undefined,
      events: events.map(({ at, ...event }) => ({ ...event, age: now - at })),
    }),
  })
    .then(async (response) => {
      // No gateway (404), no database (503) or too much (429): rest 10 minutes rather than keep sending.
      if ([404, 429, 503].includes(response.status)) pausedUntil = Date.now() + 600_000
      if (response.status === 202)
        takeChange(((await response.json()) as { account?: AccountChange }).account)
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
const INPUTS = ['pointerdown', 'keydown', 'scroll', 'wheel', 'touchstart']
const watched = new WeakSet<Window>()
function watchInput(target: Window) {
  if (watched.has(target)) return
  watched.add(target)
  for (const type of INPUTS)
    target.addEventListener(type, () => (lastInput = Date.now()), { passive: true, capture: true })
}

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
  watchInput(window)
  // Typing in an embedded tool (the AI Coach, the Resume Builder) happens in its own frame: once
  // focus moves into one from this site, its input counts too.
  window.addEventListener('blur', () =>
    setTimeout(() => {
      const frame = document.activeElement
      try {
        if (frame instanceof HTMLIFrameElement && frame.contentWindow?.document)
          watchInput(frame.contentWindow)
      } catch {
        /* Another site's frame: not ours to watch. */
      }
    }),
  )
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
