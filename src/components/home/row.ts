// A row of a Home list (Up next, Weak spots, Upcoming dates): the whole row is the button.
// Its words have 6px above and below, so the gap from one row's words to the next is 12px whether
// a row has one line or three, and the last row's words end the same distance above the card's
// edge in every list. With a mouse a one-line row is 32px tall and its target reaches 6px past it
// on each side; on a phone or touch screen the same 6px reach makes the target 44px, so the row
// keeps its own height (the app's 44px button rule would pad a one-line row and open its gap to the
// next). An icon taller than a line of words takes a negative margin (see the rows) so it hangs
// past the words instead of pushing the row.
export const HOME_ROW =
  "group relative flex min-h-0! w-full items-center gap-3 rounded-lg px-2 py-1.5 text-left transition-colors hover:bg-row before:absolute before:inset-x-0 before:-inset-y-1.5 before:content-['']"
