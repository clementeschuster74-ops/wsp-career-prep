import { useEffect, useSyncExternalStore } from 'react'

// The questions' wording loads apart from the questions themselves (data/questionText), with the
// pages that show or ask questions. A screen that names a question without waiting for them all
// (a plan item on Home) calls this: it asks for the wording and draws again once it is in, so
// data/questionIndex's `wordingOf` then has every question. A failed request leaves the numbers
// showing; the next row to appear asks again, as does any page that shows questions.
let loaded = false
const listeners = new Set<() => void>()
export function wordingLoaded() {
  loaded = true
  listeners.forEach((f) => f())
}
const subscribe = (f: () => void) => {
  listeners.add(f)
  return () => void listeners.delete(f)
}
export function useWording() {
  useEffect(() => void import('@/data/questionText').catch(() => {}), [])
  return useSyncExternalStore(subscribe, () => loaded)
}
