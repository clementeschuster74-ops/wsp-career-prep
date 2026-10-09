import { useState } from 'react'
import { reducedMotion } from './motion'

export type Theme = 'light' | 'dark'

// The theme lives as a `dark` class on <html> (set before first paint by the script in
// index.html) and in localStorage, so it survives reloads.
export function useTheme() {
  const [theme, setThemeState] = useState<Theme>(() =>
    document.documentElement.classList.contains('dark') ? 'dark' : 'light',
  )
  const setTheme = (next: Theme) => {
    // One quick crossfade of the whole page (see ::view-transition in index.css); instant where
    // that isn't supported or motion is reduced.
    const apply = () => document.documentElement.classList.toggle('dark', next === 'dark')
    // A newer toggle skips the running crossfade, which rejects its `ready`; the theme still applies.
    if (document.startViewTransition && !reducedMotion())
      document.startViewTransition(apply).ready.catch(() => {})
    else apply()
    try {
      localStorage.setItem('theme', next)
    } catch {
      // Storage can be blocked; the theme still applies for this visit.
    }
    setThemeState(next)
  }
  return [theme, setTheme] as const
}
