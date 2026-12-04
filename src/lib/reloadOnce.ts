// A tab left open across a deploy can ask for a file the new build replaced: reloading gets the
// current files. Once per build, so a file that is truly gone doesn't loop. False when this build
// already reloaded, or that can't be recorded.
export function reloadOnce() {
  try {
    // Every build already reloaded for, so builds served in turn during a deploy stop too.
    const tried = sessionStorage.getItem('chunk-reload')
    if (tried?.split(' ').includes(import.meta.url)) return false
    sessionStorage.setItem('chunk-reload', tried ? `${tried} ${import.meta.url}` : import.meta.url)
  } catch {
    return false // Storage blocked: nothing would stop a reload loop, so don't reload.
  }
  location.reload()
  return true
}
