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
