import { useState } from 'react'

// Tab-local drafts share the same privacy/lifetime boundary as last-place navigation.
// If browser storage is blocked, keep navigation safe for this page's lifetime.
const fallback = new Map<string, string>()
const prefix = 'wsp-composer-draft:'
function read(key: string) {
  if (fallback.has(key)) return fallback.get(key)!
  try {
    return sessionStorage.getItem(prefix + key) ?? ''
  } catch {
    return ''
  }
}

export function useComposerDraft(key: string): [string, (value: string) => void] {
  const [state, setState] = useState(() => ({ key, value: read(key) }))
  const value = state.key === key ? state.value : read(key)
  if (state.key !== key) setState({ key, value })
  const update = (value: string) => {
    try {
      if (value) sessionStorage.setItem(prefix + key, value)
      else sessionStorage.removeItem(prefix + key)
      fallback.delete(key)
    } catch {
      fallback.set(key, value)
    }
    setState({ key, value })
  }
  return [value, update]
}
