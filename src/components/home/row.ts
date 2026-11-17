// A row of a Home list (Up next, Weak spots, Upcoming dates): the whole row is the button.
// Its words have 6px above and below, so the gap from one row's words to the next is 12px whether
// a row has one line or three, and the last row's words end the same distance above the card's
// edge in every list. With a mouse a one-line row is 32px tall and its target reaches 6px past it
// on each side; on a phone or touch screen the same 6px reach makes the target 44px, so the row
// keeps its own height (the app's 44px button rule would pad a one-line row and open its gap to the
// next). An icon taller than a line of words takes a negative margin (see the rows) so it hangs
// past the words instead of pushing the row.
export const HOME_ROW =
  "group relative flex min-h-0! w-full items-center gap-3 rounded-sm px-2 py-1.5 text-left transition-colors hover:bg-row before:absolute before:inset-x-0 before:-inset-y-1.5 before:content-['']"
// A list of them hangs its rows' padding into the card's own: 8px at the sides, so the words line
// up with the card's title, and 6px at the foot, so the last words end where a card without rows
// ends
export const HOME_ROWS = '-mx-2 -mb-1.5'
// A list of them: with four rows or more they spread over the card's height, the last ending at
// its foot; fewer stay together at the top
export const spreadRows = (count: number) => (count >= 4 ? 'justify-between' : '')
