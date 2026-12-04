import { useRef, useState } from 'react'

// A reply being written (aiTransport's `onText`): its words so far stand in for the typing mark,
// looking like the message they become. `wrote` says a message opens with such a reply, so its
// words are already on screen and it doesn't animate in a second time.
export function useWriting() {
  const [soFar, setSoFar] = useState('')
  const [written, setWritten] = useState<string[]>([])
  const last = useRef('')
  return {
    soFar,
    onText: (text: string) => {
      last.current = text
      setSoFar(text)
    },
    // The turn is over: what was written is now a message, or was dropped.
    end: () => {
      const said = last.current
      last.current = ''
      if (said) setWritten((all) => [...all, said])
      setSoFar('')
    },
    wrote: (text: string) => written.some((said) => text.startsWith(said)),
  }
}

// Keeps the newest words of a reply being written in view, unless the reader has scrolled back
// more than a few lines to reread something. `end` is the last thing in the conversation.
export function followWriting(end: Element | null | undefined) {
  if (!end) return
  let scroller = end.parentElement
  while (
    scroller &&
    !(
      scroller.scrollHeight > scroller.clientHeight &&
      /auto|scroll/.test(getComputedStyle(scroller).overflowY)
    )
  )
    scroller = scroller.parentElement
  const floor = scroller ? scroller.getBoundingClientRect().bottom : window.innerHeight
  if (end.getBoundingClientRect().bottom - floor < 160) end.scrollIntoView?.({ block: 'nearest' })
}
