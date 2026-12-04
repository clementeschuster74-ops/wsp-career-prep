import { startTransition, useEffect, useState, type ComponentType } from 'react'
import { welcomeDue } from './welcomeDue'

// A page in a file of its own, shown as soon as that file is here and the page has rendered.
//
// React.lazy is not used for pages: it shows the Suspense fallback first even when the file loaded
// long ago, and React then holds the page back until 300 ms after that fallback appeared (its
// fallback throttle). Every first open of a page already fetched was a blank 300 ms, and so was
// Home on a repeat visit.
//
// A page's first open is in two steps. Its first render is empty, so the click that opened it
// paints at once (the phone menu closes, the sidebar's mark moves). The page itself then renders
// as a transition, which React works through in slices without blocking the next tap or key, and
// shows the moment it is done. Once it has shown, every later mount renders it at once, as
// React.lazy does: going back to a page lands on its content (and its scroll position), and a page
// that remounts in place doesn't blink.
//
// The first screen of a visit that goes straight in is the exception: nothing has shown yet, so
// there is no tap to answer, and a page whose file is already here renders with the frame around
// it, in one step. After the log-in there is: the tap that finished it.
//
// `preload` asks for the file ahead of the first render (a failed request can be asked for again).
// A file that can't be loaded throws from the page's render, as a failed React.lazy does, so
// main.tsx's handler takes it: reload once for a replaced build, else the Crashed screen.
// An `optional` piece of a page (a card below the first screen) is left out instead, and its next
// mount asks again: the page around it works without it.
let landed = typeof window !== 'undefined' && welcomeDue()
export function lazyPage<P extends object>(
  load: () => Promise<ComponentType<P>>,
  optional = false,
) {
  let Loaded: ComponentType<P> | undefined
  let loading: Promise<ComponentType<P>> | undefined
  let shown = false
  const preload = () =>
    (loading ??= load().then(
      (page) => (Loaded = page),
      (error: unknown) => {
        loading = undefined
        throw error
      },
    ))
  function Page(props: P) {
    const [state, setState] = useState<{ Page?: ComponentType<P> } | { error: unknown }>(() =>
      shown || !landed ? { Page: Loaded } : {},
    )
    const here = 'Page' in state && !!state.Page
    useEffect(() => {
      if (here) landed = true
    }, [here])
    useEffect(() => {
      let live = true
      const show = (page: ComponentType<P>) => {
        shown = true
        // Nothing to do for a page that mounted already showing.
        if (live)
          startTransition(() =>
            setState((was) => ('Page' in was && was.Page ? was : { Page: page })),
          )
      }
      if (Loaded) show(Loaded)
      else preload().then(show, (error: unknown) => live && setState({ error }))
      return () => {
        live = false
      }
    }, [])
    if ('error' in state) {
      if (optional) return null
      throw state.error
    }
    return state.Page ? <state.Page {...props} /> : null
  }
  return Object.assign(Page, { preload })
}
