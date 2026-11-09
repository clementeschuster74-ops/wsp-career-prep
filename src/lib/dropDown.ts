import { useLayoutEffect, type RefObject } from 'react'

// Menus open downward, never flipped up over their button. When the window is short below the
// button, the page scrolls up just enough for a menu of `height` to fit (then, at the page's end,
// any box the button scrolls in); when nothing can scroll further, the menu keeps what room there
// is and scrolls inside. Returns that room, in pixels, under the button less `gap`.
export function makeRoomBelow(button: Element, height: number, gap = 8) {
  const room = () => innerHeight - button.getBoundingClientRect().bottom - gap
  const boxes: Element[] = []
  for (let e = button.parentElement; e; e = e.parentElement) {
    const { overflowY } = getComputedStyle(e)
    if ((overflowY === 'auto' || overflowY === 'scroll') && e.scrollHeight > e.clientHeight)
      boxes.push(e)
  }
  for (const box of [document.scrollingElement, ...boxes]) {
    const short = height - room()
    if (short <= 0) break
    box?.scrollBy({ top: short, behavior: 'instant' })
  }
  return room()
}

// A menu that has just opened under its button: before it paints, makes room for it (makeRoomBelow)
// and gives it what room there is as `--menu-room`, for its `max-height` to use (the menu scrolls
// inside, with at least one row showing). The room is what's left under the button after the menu's
// own top margin, less `edge`, how far short of the window's foot the menu stays. The margin is read
// from the style, not measured, since the menu fades in from a few pixels higher.
export function useRoomBelow(
  open: boolean,
  button: RefObject<Element | null>,
  menu: RefObject<HTMLElement | null>,
  edge = 8,
) {
  useLayoutEffect(() => {
    const trigger = button.current
    const list = menu.current
    if (!open || !trigger || !list) return
    const margin = parseFloat(getComputedStyle(list).marginTop) || 0
    const room = makeRoomBelow(trigger, list.offsetHeight, margin + edge)
    list.style.setProperty('--menu-room', `${Math.max(room, 44)}px`)
  }, [open, button, menu, edge])
}
