// The address the app is at. Opened as one file from disk it has no paths of its own, so the
// address is the hash. Apart from the router so the first file to run (boot.ts) can read it
// before React is here.
export const fileMode = () =>
  window.location.protocol === 'file:' || import.meta.env.MODE === 'standalone'
export const current = () =>
  fileMode()
    ? window.location.hash.slice(1) || '/home'
    : window.location.pathname + window.location.search

export const currentUrl = () => new URL(current(), 'https://local.invalid')
