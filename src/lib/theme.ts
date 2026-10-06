import { useState } from 'react'

export type Theme = 'light' | 'dark'

// The theme lives as a `dark` class on <html> (set before first paint by the script in
// index.html) and in localStorage, so it survives reloads.
export function useTheme() {
  const [theme, setThemeState] = useState<Theme>(() =>
    document.documentElement.classList.contains('dark') ? 'dark' : 'light',
  )
  const setTheme = (next: Theme) => {
    document.documentElement.classList.toggle('dark', next === 'dark')
    try {
      localStorage.setItem('theme', next)
    } catch {
      // Storage can be blocked; the theme still applies for this visit.
    }
    setThemeState(next)
  }
  return [theme, setTheme] as const
}
