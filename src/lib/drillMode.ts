import { speechSupported, voiceSupported } from './speech'

// How a drill runs: talking with the interviewer, or in the chat (typing, with dictation as a
// button there).
export type DrillMode = 'voice' | 'chat'

// The drill starts the way the student last answered, talking by default (the most interview-like),
// falling back to the chat where the browser can't talk. Switching inside the drill updates it.
const MODE_KEY = 'drill-mode'
export function loadDrillMode(): DrillMode {
  let saved: string | null = null
  try {
    saved = localStorage.getItem(MODE_KEY)
  } catch {
    // Storage can be blocked; fall back to the default.
  }
  // Earlier saves of "type" or "dictate" both mean the chat.
  if (saved && saved !== 'voice') return 'chat'
  return speechSupported && voiceSupported ? 'voice' : 'chat'
}
export function saveDrillMode(mode: DrillMode) {
  try {
    localStorage.setItem(MODE_KEY, mode)
  } catch {
    // Storage can be blocked; the choice still applies for this drill.
  }
}

// Whether the student has said how they want to answer. Before the first drill the question page
// asks once (questions/DrillModeAsk); any saved mode counts, whether picked there or by switching
// in a drill. Where the browser can't talk there's nothing to ask.
export function hasChosenDrillMode(): boolean {
  if (!(speechSupported && voiceSupported)) return true
  try {
    return localStorage.getItem(MODE_KEY) !== null
  } catch {
    return true
  }
}
