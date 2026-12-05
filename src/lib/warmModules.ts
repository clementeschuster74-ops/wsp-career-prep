import { useSyncExternalStore } from 'react'
import { workspaceOrigin } from './workspace'

// Once the app's first screen is up and its own pages are in, the embedded modules start in the
// background, in every browser: the Coach, then the Resume Builder (with Networking). Opening one
// then shows it at once rather than after its download and the 3 to 4 seconds of start-up work it
// needs on a mid-range phone (measured in docs/CURRENT_STATE.md, "Module loading"). App mounts
// their frames as `useWarmModules` counts up; each stays unseen and unreachable until it is opened
// (`[inert]`, index.css).
//
// A module's frame shares the app's thread, and its start-up runs tasks of up to 0.8 s there on
// that phone (measured). So each step begins only on Home, never under a drill, a study session or
// an interview with its voice and streamed replies; it waits there for a pause in the student's
// input; and the modules start one at a time: a tap can only land on one module's start-up.
//
// The first step is the Coach's download alone: its page and, where the build moved the page's
// script into a file of its own (scripts/split-coach.mjs), that file, which the page's reply names.
// 1.6 MB as sent (3.3 MB where the build made neither), into the browser's cache where the
// Coach's frame then finds both. A download takes none of the app's thread, so the Coach's
// start-up begins at a pause of its own, not whenever the download ends. It is also the speed
// check, in every browser: the download's first megabyte not in within four seconds is a link
// under about 0.5 Mbps (0.6 where it goes gzipped), where the Coach would take half a minute or
// more, and the rest is left for when the student opens the Coach.
export const COACH_PAGE = '/coach/?view=coach'
async function download(url: string, slow = Date.now() + 4000, bytes = 0): Promise<true | void> {
  const response = await fetch(url)
  if (!response.ok) return // the workspace is not serving it: nothing to start
  const reader = response.body!.getReader()
  for (;;) {
    const { done, value } = await reader.read()
    if (done) break
    bytes += value.length
    if (bytes < 1e6 && Date.now() > slow) return void reader.cancel()
  }
  const script = /<(\/coach\/files\/[0-9a-f]{16}\.js)>/.exec(response.headers.get('Link') ?? '')
  return script ? download(new URL(script[1], url).href, slow, bytes) : true
}

const QUIET = 2000
// Before the student's first input a pause says nothing, and a first tap is likeliest in the
// seconds after Home shows, so the first step waits longer on a page nobody has touched. A page
// that is only loaded and measured (Lighthouse stops a few seconds after the last request) stays
// quiet: with the modules starting inside its recording it scored 82, without them 87.
const UNTOUCHED = 10000
// Back and Forward change the page with none of the others.
const INPUTS = ['pointerdown', 'keydown', 'wheel', 'touchmove', 'popstate']
let touched = false // from the app's start: the steps are only armed once its own pages are in
for (const input of INPUTS)
  window.addEventListener(input, () => (touched = true), {
    capture: true,
    passive: true,
    once: true,
  })
let coachPage = '' // set once: where the steps may run at all
let onHome = () => false
let step = 0 // taken so far: 1 the Coach's page, 2 the Coach's start, 3 the Resume Builder's
let waiting = false
let settled = false // the Coach is ready, or has failed
const listeners = new Set<() => void>()

function next() {
  if (waiting || step === 3) return
  waiting = true
  let timer = 0
  const start = () => {
    if (!onHome()) return // on another page: the input that brings Home back starts the wait again
    for (const input of INPUTS) window.removeEventListener(input, wait, true)
    waiting = false
    if (++step === 1)
      // Offline, or the download broke: like too slow, the Coach starts when it is opened.
      return void download(coachPage).then(
        (fast) => fast && next(),
        () => {},
      )
    for (const listener of listeners) listener()
    if (settled) next()
  }
  const wait = () => {
    window.clearTimeout(timer)
    timer = window.setTimeout(start, step || touched ? QUIET : UNTOUCHED)
  }
  for (const input of INPUTS) window.addEventListener(input, wait, { capture: true, passive: true })
  wait()
}

// Not where the browser says the student is saving data (Chromium's Save-Data): a module is
// megabytes the first time.
export function warmModules(home: () => boolean) {
  const origin = workspaceOrigin(window.location)
  if (
    coachPage ||
    !origin ||
    (navigator as Navigator & { connection?: { saveData?: boolean } }).connection?.saveData
  )
    return
  coachPage = origin + COACH_PAGE
  onHome = home
  next()
}

// The Coach has started, or failed to: the Resume Builder may start at the student's next pause.
export function coachSettled() {
  settled = true
  if (step === 2) next()
}

// How many modules may start: 1 the Coach, 2 the Resume Builder too.
export const useWarmModules = () =>
  useSyncExternalStore(
    (listener) => {
      listeners.add(listener)
      return () => listeners.delete(listener)
    },
    () => Math.max(0, step - 1),
  )
