import { useLayoutEffect, useRef, type ReactNode } from 'react'
import { exit } from '@/lib/motion'
import { cn } from '@/lib/utils'

// Native modality keeps background controls inert and restores focus on dismissal; while it's open
// the page doesn't scroll (index.css). `drawer` docks
// it to the right edge (it slides in from there); otherwise it rises into place. Escape and the
// backdrop play its exit before `onClose`, as does any button inside marked `data-close`.
export function Modal({
  children,
  label,
  drawer = false,
  className,
  onClose,
}: {
  children: ReactNode
  label: string
  drawer?: boolean
  className?: string
  onClose: () => void
}) {
  const ref = useRef<HTMLDialogElement>(null)
  const close = (dialog: HTMLDialogElement) => exit(dialog, onClose)
  useLayoutEffect(() => {
    const dialog = ref.current!
    const previous = document.activeElement as HTMLElement | null
    dialog.showModal()
    // Its first field takes focus (showModal alone lands on the first button, often Close).
    dialog.querySelector<HTMLElement>('input, textarea')?.focus()
    return () => {
      dialog.close()
      if (previous?.isConnected) previous.focus({ preventScroll: true })
    }
  }, [])
  return (
    <dialog
      ref={ref}
      aria-label={label}
      aria-modal="true"
      data-drawer={drawer || undefined}
      className={cn(
        'workspace-modal fixed inset-0 m-0 h-dvh max-h-none w-full max-w-none border-0 bg-transparent p-0 text-ink backdrop:bg-black/25 open:flex',
        drawer && 'justify-end',
        className,
      )}
      onKeyDown={(event) => {
        if (!event.metaKey && !event.ctrlKey) event.stopPropagation()
        if (event.key !== 'Tab') return
        const controls = [
          ...event.currentTarget.querySelectorAll<HTMLElement>(
            'button:not(:disabled), a[href], input:not(:disabled), select:not(:disabled), [tabindex="0"]',
          ),
        ].filter((element) => element.getClientRects().length)
        const first = controls[0],
          last = controls.at(-1)
        if (event.shiftKey && document.activeElement === first) {
          event.preventDefault()
          last?.focus()
        } else if (!event.shiftKey && document.activeElement === last) {
          event.preventDefault()
          first?.focus()
        }
      }}
      onCancel={(event) => {
        event.preventDefault()
        close(event.currentTarget)
      }}
      onPointerDown={(event) => {
        if (event.target !== event.currentTarget) return
        event.preventDefault()
        close(event.currentTarget)
      }}
      onClick={(event) => {
        if ((event.target as Element).closest('[data-close]')) close(event.currentTarget)
      }}
    >
      {children}
    </dialog>
  )
}
