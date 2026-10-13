import { useEffect, useEffectEvent, type RefObject } from 'react'

// Closes a menu or popover on a press outside `root` or on Escape (`escape` says which, so Escape
// can hand focus back to its button while a click elsewhere leaves focus where it went).
export function useDismiss(
  open: boolean,
  root: RefObject<HTMLElement | null>,
  close: (escape: boolean) => void,
) {
  const onPointerDown = useEffectEvent((e: PointerEvent) => {
    if (!root.current?.contains(e.target as Node)) close(false)
  })
  const onKeyDown = useEffectEvent((e: KeyboardEvent) => {
    if (e.key === 'Escape') close(true)
  })
  useEffect(() => {
    if (!open) return
    document.addEventListener('pointerdown', onPointerDown)
    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('pointerdown', onPointerDown)
      document.removeEventListener('keydown', onKeyDown)
    }
  }, [open])
}
