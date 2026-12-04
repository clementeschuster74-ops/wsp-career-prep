import { useSyncExternalStore } from 'react'
import { workspaceOrigin } from './workspace'

// Once the app's first screen is up and its own pages are in, the embedded modules start in the
// background: the Coach, then the Resume Builder (with Networking). Opening one then shows it at
// once rather than after its download and the 3 to 4 seconds of start-up work it needs on a
// mid-range phone (measured in docs/CURRENT_STATE.md, "Module loading"). App mounts their frames as
// `useWarmModules` counts up; each stays unseen and unreachable until it is opened (`[inert]`,
// index.css).
//
// A module's frame shares the app's thread, and its start-up runs tasks of up to 0.8 s there on
// that phone (measured). So each one starts only on Home, never under a drill, a study session or
// an interview with its voice and streamed replies; it waits there for a pause in the student's
// input; and they start one at a time: a tap can only land on one module's start-up, never both.
const QUIET = 2000
let onHome: (() => boolean) | null = null
let started = 0 // modules that may start: 1 the Coach, 2 the Resume Builder too
let waiting = false
let settled = false // the Coach is ready, or has failed
const listeners = new Set<() => void>()

function next() {
  if (waiting || started === 2) return
  waiting = true
  let timer = 0
  // Back and Forward change the page with none of the others.
  const inputs = ['pointerdown', 'keydown', 'wheel', 'touchmove', 'popstate']
  const start = () => {
    if (!onHome?.()) return // on another page: the input that brings Home back starts the wait again
    for (const input of inputs) window.removeEventListener(input, wait, true)
    waiting = false
    started++
    for (const listener of listeners) listener()
    if (settled) next()
  }
  const wait = () => {
    window.clearTimeout(timer)
    timer = window.setTimeout(start, QUIET)
  }
  for (const input of inputs) window.addEventListener(input, wait, { capture: true, passive: true })
  wait()
}

// Only where the browser itself says the connection is fast and not metered (4G or better, no
// Save-Data): a module is megabytes the first time. Only Chromium says; elsewhere a module starts
// when it is opened.
export function warmModules(home: () => boolean) {
  const connection = (
    navigator as Navigator & { connection?: { saveData?: boolean; effectiveType?: string } }
  ).connection
  if (
    onHome ||
    !workspaceOrigin(window.location) ||
    connection?.effectiveType !== '4g' ||
    connection.saveData
  )
    return
  onHome = home
  next()
}

// The Coach has started, or failed to: the Resume Builder may start at the student's next pause.
export function coachSettled() {
  settled = true
  if (onHome && started === 1) next()
}

export const useWarmModules = () =>
  useSyncExternalStore(
    (listener) => {
      listeners.add(listener)
      return () => listeners.delete(listener)
    },
    () => started,
  )
