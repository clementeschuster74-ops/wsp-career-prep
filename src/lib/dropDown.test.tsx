import { renderHook } from '@testing-library/react'
import { useRoomBelow } from './dropDown'

const windowHeight = window.innerHeight

// jsdom lays nothing out, so the geometry is set here: a window 600px high, a button whose foot
// is at `buttonBottom`, and a menu `height` tall, `margin` under it. Scrolling the page moves the
// button up by what it scrolls, as it would.
function menuUnder(buttonBottom: number, height: number, { scrolls = true, margin = 4 } = {}) {
  Object.defineProperty(window, 'innerHeight', { configurable: true, value: 600 })
  const at = { bottom: buttonBottom }
  const scrollBy = vi.fn(({ top }: ScrollToOptions) => {
    if (scrolls) at.bottom -= top ?? 0
  })
  Object.defineProperty(document, 'scrollingElement', { configurable: true, value: { scrollBy } })
  const button = document.createElement('button')
  button.getBoundingClientRect = () => ({ bottom: at.bottom }) as DOMRect
  const menu = document.createElement('div')
  menu.style.marginTop = `${margin}px`
  Object.defineProperty(menu, 'offsetHeight', { value: height })
  document.body.append(button, menu)
  return {
    scrollBy,
    menu,
    open: (isOpen = true, edge?: number) =>
      renderHook(() => useRoomBelow(isOpen, { current: button }, { current: menu }, edge)),
    room: () => menu.style.getPropertyValue('--menu-room'),
  }
}

afterEach(() => {
  document.body.replaceChildren()
  Reflect.deleteProperty(document, 'scrollingElement')
  Object.defineProperty(window, 'innerHeight', { configurable: true, value: windowHeight })
})

test('a menu with room under its button is left to its own height', () => {
  const under = menuUnder(100, 200)
  under.open()
  expect(under.scrollBy).not.toHaveBeenCalled()
  // Under the button, less the menu's 4px margin and 8px short of the window's foot
  expect(under.room()).toBe('488px')
})

test('a short window scrolls the page up by what the menu needs, then gives it the room made', () => {
  const under = menuUnder(500, 300)
  under.open()
  // 88px of room (600 - 500 - 12) for a menu 300px tall: 212px short
  expect(under.scrollBy).toHaveBeenCalledWith({ top: 212, behavior: 'instant' })
  expect(under.room()).toBe('300px')
})

test('when nothing can scroll, the menu keeps what room there is and scrolls inside', () => {
  const under = menuUnder(500, 300, { scrolls: false })
  under.open()
  expect(under.room()).toBe('88px')
})

test('a menu always keeps a row showing, even with no room at all', () => {
  const under = menuUnder(595, 300, { scrolls: false })
  under.open()
  expect(under.room()).toBe('44px')
})

test('the margin and the distance kept from the window’s foot are the menu’s own', () => {
  const under = menuUnder(100, 200, { margin: 6 })
  under.open(true, 6)
  expect(under.room()).toBe('488px')
  const wider = menuUnder(100, 200, { margin: 0 })
  wider.open(true, 8)
  expect(wider.room()).toBe('492px')
})

test('a closed menu is left alone', () => {
  const under = menuUnder(500, 300)
  under.open(false)
  expect(under.scrollBy).not.toHaveBeenCalled()
  expect(under.room()).toBe('')
})
