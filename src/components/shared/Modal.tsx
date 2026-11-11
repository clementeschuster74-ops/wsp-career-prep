import { X } from 'lucide-react'
import { useLayoutEffect, useRef, type FormEvent, type ReactNode, type SyntheticEvent } from 'react'
import { exit } from '@/lib/motion'
import { cn } from '@/lib/utils'

// Native modality keeps background controls inert and restores focus on dismissal; while it's open
// the page doesn't scroll (index.css). `drawer` docks
// it to the right edge (it slides in from there); otherwise it rises into place. Escape and the
// backdrop play its exit before `onClose`, as does any button inside marked `data-close`; the
// backdrop asks first when a form's text has changed (a stray tap shouldn't lose it).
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
  // Each field's text just before the student first edits it (a key, paste, cut or drop), not at
  // opening, so a field the dialog fills in after opening isn't counted as typed. A tap outside
  // after typing in a form asks before losing it (a dialog that saves as you type, like a note, has
  // no form and closes at once). A field never edited wasn't typed in. Spaces and bullets alone
  // aren't typing: a key-points field starts with "• " on focus.
  const opened = useRef(new Map<Element, string>())
  const firstEdit = ({ target: f }: SyntheticEvent) => {
    if (
      (f instanceof HTMLInputElement || f instanceof HTMLTextAreaElement) &&
      !opened.current.has(f)
    )
      opened.current.set(f, f.value)
  }
  const words = (text = '') => text.replace(/[•\s]+/g, ' ').trim()
  const fields = (dialog: HTMLDialogElement) =>
    dialog.querySelectorAll<HTMLInputElement | HTMLTextAreaElement>(
      'textarea, input:not([type=checkbox], [type=radio], [type=button], [type=submit])',
    )
  const typed = (dialog: HTMLDialogElement) =>
    !!dialog.querySelector('form') &&
    [...fields(dialog)].some(
      (f) => opened.current.has(f) && words(f.value) !== words(opened.current.get(f)),
    )
  useLayoutEffect(() => {
    const dialog = ref.current!
    const previous = document.activeElement as HTMLElement | null
    dialog.showModal()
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
      onKeyDownCapture={firstEdit}
      onPasteCapture={firstEdit}
      onCutCapture={firstEdit}
      onDropCapture={firstEdit}
      onCancel={(event) => {
        event.preventDefault()
        close(event.currentTarget)
      }}
      onPointerDown={(event) => {
        if (event.target !== event.currentTarget) return
        event.preventDefault()
        const dialog = event.currentTarget
        if (!typed(dialog) || window.confirm('Discard what you typed?')) close(dialog)
      }}
      onClick={(event) => {
        if ((event.target as Element).closest('[data-close]')) close(event.currentTarget)
      }}
    >
      {children}
    </dialog>
  )
}

// The app's small dialogs (a note, a confirmation, a set, your own question): a Surface card with
// the title and Close, then its content. With `onSubmit` the card is the form, so Enter submits.
export function DialogCard({
  title,
  width = 480,
  noValidate,
  onSubmit,
  onClose,
  children,
}: {
  title: string
  width?: number
  noValidate?: boolean
  onSubmit?: () => void
  onClose: () => void
  children: ReactNode
}) {
  const Card = onSubmit ? 'form' : 'div'
  return (
    <Modal label={title} onClose={onClose}>
      <Card
        noValidate={noValidate}
        onSubmit={(e: FormEvent) => {
          e.preventDefault()
          onSubmit?.()
        }}
        style={{ width: `min(${width}px, calc(100vw - 32px))` }}
        className="m-auto max-h-[calc(100dvh-32px)] overflow-y-auto rounded-xl border border-card-border bg-surface p-5 shadow-lg"
      >
        <div className="flex items-start gap-3">
          <h2 className="min-w-0 flex-1 pt-2.5 text-[16px] font-semibold break-words text-ink-strong">
            {title}
          </h2>
          <button
            type="button"
            aria-label="Close"
            data-close
            className="-mt-1 -mr-2 flex size-11 shrink-0 items-center justify-center rounded-lg text-icon-muted hover:bg-row hover:text-ink-strong"
          >
            <X className="size-4" strokeWidth={2} />
          </button>
        </div>
        {children}
      </Card>
    </Modal>
  )
}
