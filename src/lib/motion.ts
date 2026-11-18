import { useCallback, useLayoutEffect, useRef } from 'react'

// The motion helpers behind DESIGN.md's Motion section. CSS does the animating; these measure,
// hold a closing element for its exit, or play a one-off animation over a change that has already
// happened. None of them delays a state change, and all of them stand down under reduced motion.

export const reducedMotion = () =>
  !window.matchMedia || window.matchMedia('(prefers-reduced-motion: reduce)').matches

// A scroll's behavior: smooth, or at once under reduced motion.
export const smooth = (): ScrollBehavior => (reducedMotion() ? 'auto' : 'smooth')

// A motion token from index.css (`--motion-*`), so durations and easing live in one place.
export const token = (name: string) =>
  getComputedStyle(document.documentElement).getPropertyValue(`--motion-${name}`).trim()

// Production CSS can shorten milliseconds to seconds; Web Animations always takes milliseconds.
export function motionDuration(name: string) {
  const value = token(name)
  return parseFloat(value) * (value.endsWith('ms') ? 1 : 1000)
}

// Plays `keyframes` on an element once, on top of whatever just changed.
export function play(
  el: Element | null | undefined,
  keyframes: Keyframe[],
  duration = 'reveal',
  easing = token('ease-out'),
) {
  if (!el?.animate || reducedMotion()) return
  el.animate(keyframes, { duration: motionDuration(duration), easing })
}

// Sets data-closing on an element so its CSS exit plays, then calls `done` (at once when there is
// nothing to play). A second call while it's closing does nothing.
export function exit(el: HTMLElement | null | undefined, done: () => void) {
  if (!el?.getAnimations || reducedMotion()) return done()
  if (el.hasAttribute('data-closing')) return
  el.setAttribute('data-closing', '')
  const finite = el
    .getAnimations({ subtree: true })
    .filter((a) => a.effect?.getComputedTiming().endTime !== Infinity)
  Promise.all(finite.map((a) => a.finished)).then(done, done)
}

const SELECTED = "[aria-selected='true'], [aria-pressed='true']"

// Puts a control's indicator (its ::before, .slide-indicator in index.css) over the item matching
// `selector`, from that item's box as --x, --y, --w and --h, or fades it out when none matches. It
// snaps into place when it first shows; it slides only when `slide` and it's already showing.
export function placeIndicator(box: HTMLElement, selector: string, slide: boolean) {
  const el = box.querySelector<HTMLElement>(selector)
  if (!el?.offsetParent) return box.removeAttribute('data-indicator')
  // Its offset within the control, through any positioned wrapper (a tooltip, say).
  let x = 0
  let y = 0
  for (let n: Element | null = el; n instanceof HTMLElement && n !== box; n = n.offsetParent) {
    x += n.offsetLeft
    y += n.offsetTop
  }
  const at = Object.entries({
    '--x': `${x}px`,
    '--y': `${y}px`,
    '--w': `${el.offsetWidth}px`,
    '--h': `${el.offsetHeight}px`,
  })
  const shown = box.hasAttribute('data-indicator')
  if (shown && at.every(([k, v]) => box.style.getPropertyValue(k) === v)) return
  if (!(slide && shown)) box.setAttribute('data-indicator', 'snap')
  for (const [k, v] of at) box.style.setProperty(k, v)
  if (box.dataset.indicator !== 'snap') return
  // Settle the snapped position before sliding is switched back on.
  void box.offsetWidth
  box.setAttribute('data-indicator', 'slide')
}

// One indicator that slides between a control's items as the selection (`key`) changes, and snaps
// to them as the layout resizes. Returns the ref for the control.
export function useIndicator<T extends HTMLElement>(key: unknown, selector = SELECTED) {
  const box = useRef<T | null>(null)
  useLayoutEffect(() => {
    if (box.current) placeIndicator(box.current, selector, true)
  }, [key, selector])
  return useCallback(
    (el: T | null) => {
      box.current = el
      if (!el) return
      const observer = new ResizeObserver(() => placeIndicator(el, selector, false))
      observer.observe(el)
      for (const child of el.children) observer.observe(child)
      return () => observer.disconnect()
    },
    [selector],
  )
}

// Eases a box's height when its content is swapped (`key` changes), from the height it had to the
// new content's, and fades the new content in. Instant where motion is reduced.
export function useHeightShift<T extends HTMLElement>(key: unknown) {
  const ref = useRef<T>(null)
  const height = useRef(0)
  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return
    const observer = new ResizeObserver(() => (height.current = el.offsetHeight))
    observer.observe(el)
    return () => observer.disconnect()
  }, [])
  useLayoutEffect(() => {
    const el = ref.current
    const from = height.current
    if (!el?.animate || !from || reducedMotion()) return
    for (const a of el.getAnimations()) a.cancel()
    const to = el.offsetHeight
    if (to === from) return
    const frame = (h: number) => ({ height: `${h}px`, overflow: 'clip' })
    play(el, [frame(from), frame(to)], 'disclosure')
    play(el, [{ opacity: 0 }, { opacity: 1 }])
  }, [key])
  return ref
}
