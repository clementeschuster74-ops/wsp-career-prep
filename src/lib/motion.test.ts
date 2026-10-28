import { placeIndicator, play } from './motion'

test.each([
  ['180ms', 180],
  ['.18s', 180],
  ['0s', 0],
])('play keeps the CSS duration %s in milliseconds', (css, milliseconds) => {
  const el = document.createElement('div')
  const animate = vi.fn<Element['animate']>()
  el.animate = animate
  vi.stubGlobal('matchMedia', () => ({ matches: false }))
  document.documentElement.style.setProperty('--motion-reveal', css)
  try {
    play(el, [{ opacity: 0 }, { opacity: 1 }], 'reveal', 'linear')
    expect(animate).toHaveBeenCalledWith([{ opacity: 0 }, { opacity: 1 }], {
      duration: milliseconds,
      easing: 'linear',
    })
  } finally {
    document.documentElement.style.removeProperty('--motion-reveal')
    vi.unstubAllGlobals()
  }
})

test('play leaves the state change instant when reduced motion is requested', () => {
  const el = document.createElement('div')
  const animate = vi.fn<Element['animate']>()
  el.animate = animate
  vi.stubGlobal('matchMedia', () => ({ matches: true }))
  try {
    play(el, [{ opacity: 0 }, { opacity: 1 }], 'reveal', 'linear')
    expect(animate).not.toHaveBeenCalled()
  } finally {
    vi.unstubAllGlobals()
  }
})

// jsdom has no layout: give each element the box it would have.
function box(el: HTMLElement, parent: Element | null, left: number, width: number, top = 2) {
  for (const [k, v] of Object.entries({
    offsetParent: parent,
    offsetLeft: left,
    offsetTop: top,
    offsetWidth: width,
    offsetHeight: 32,
  }))
    Object.defineProperty(el, k, { configurable: true, value: v })
}

function control() {
  const group = document.createElement('div')
  group.innerHTML =
    '<button aria-pressed="false"></button><span><button aria-pressed="false"></button></span>'
  const [a, wrap] = [...group.children] as HTMLElement[]
  const b = wrap.firstElementChild as HTMLElement
  box(a, group, 2, 60)
  box(wrap, group, 64, 72) // a positioned wrapper (a tooltip) around the second item
  box(b, wrap, 0, 72, 0)
  const press = (el: HTMLElement | null) =>
    [a, b].forEach((x) => x.setAttribute('aria-pressed', String(x === el)))
  return { group, a, b, press }
}

const vars = (el: HTMLElement) =>
  ['--x', '--y', '--w', '--h'].map((k) => el.style.getPropertyValue(k)).join(' ')
const SELECTED = "[aria-pressed='true']"

test('the indicator hides with nothing selected, snaps on first show, then slides', () => {
  const { group, a, b, press } = control()
  placeIndicator(group, SELECTED, true)
  expect(group.hasAttribute('data-indicator')).toBe(false)

  press(a)
  placeIndicator(group, SELECTED, true)
  expect(vars(group)).toBe('2px 2px 60px 32px')
  // Snapped into place, then left ready to slide.
  expect(group.dataset.indicator).toBe('slide')

  // Through the wrapper, to the item's offset within the control.
  press(b)
  placeIndicator(group, SELECTED, true)
  expect(vars(group)).toBe('64px 2px 72px 32px')
  expect(group.dataset.indicator).toBe('slide')

  press(null)
  placeIndicator(group, SELECTED, true)
  expect(group.hasAttribute('data-indicator')).toBe(false)
})

test('a resize moves it without sliding, and an unchanged layout leaves it alone', () => {
  const { group, a, press } = control()
  press(a)
  placeIndicator(group, SELECTED, false)
  const observer = new MutationObserver(() => {})
  observer.observe(group, { attributeFilter: ['data-indicator'], attributeOldValue: true })
  placeIndicator(group, SELECTED, false)
  expect(observer.takeRecords()).toHaveLength(0)
  box(a, group, 2, 80)
  placeIndicator(group, SELECTED, false)
  // Snapped (no slide), then ready to slide again.
  expect(observer.takeRecords().map((r) => r.oldValue)).toEqual(['slide', 'snap'])
  expect(group.dataset.indicator).toBe('slide')
  expect(vars(group)).toBe('2px 2px 80px 32px')
})
