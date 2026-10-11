import { Download, RotateCcw, Upload, X } from 'lucide-react'
import { useRef, useState, type ReactNode } from 'react'
import { backupText, readBackup, resetProgress, restoreBackup } from '@/data/progress'
import { ActionMenu } from '@/components/shared/ActionMenu'
import { Modal } from '@/components/shared/Modal'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import { cn } from '@/lib/utils'

type Ask =
  | { kind: 'restore'; json: string; savedAt?: string }
  | { kind: 'reset' }
  | { kind: 'error'; message: string }

// "…" beside the role on Progress: everything is saved only in this browser, so the student can
// download it as a file, restore it from one (here or on another device), or start over. Restore
// and Reset replace what's here, so each asks first; a file that isn't a backup says so.
export function ProgressMenu() {
  const [ask, setAsk] = useState<Ask | null>(null)
  const fileRef = useRef<HTMLInputElement>(null)
  const download = () => {
    const url = URL.createObjectURL(new Blob([backupText()], { type: 'application/json' }))
    const a = document.createElement('a')
    a.href = url
    a.download = `wsp-interview-prep-progress-${new Date().toISOString().slice(0, 10)}.json`
    a.click()
    URL.revokeObjectURL(url)
  }
  const choose = async (file: File | undefined) => {
    if (!file) return
    const json = await file.text()
    try {
      setAsk({ kind: 'restore', json, savedAt: readBackup(json).savedAt })
    } catch (e) {
      setAsk({ kind: 'error', message: (e as Error).message })
    }
  }
  const close = () => setAsk(null)
  return (
    <>
      <ActionMenu
        label="Progress actions"
        className="text-icon-muted hover:text-ink-strong"
        actions={[
          { icon: Download, label: 'Download backup', onSelect: download },
          { icon: Upload, label: 'Restore from backup…', onSelect: () => fileRef.current?.click() },
          { icon: RotateCcw, label: 'Reset progress…', onSelect: () => setAsk({ kind: 'reset' }) },
        ]}
      />
      <input
        ref={fileRef}
        type="file"
        accept="application/json,.json"
        hidden
        aria-label="Backup file"
        onChange={(e) => {
          void choose(e.target.files?.[0])
          e.target.value = ''
        }}
      />
      {ask?.kind === 'restore' && (
        <Confirm
          title="Restore this backup?"
          action="Restore"
          onConfirm={() => restoreBackup(ask.json)}
          onClose={close}
        >
          It replaces the progress saved in this browser
          {ask.savedAt ? ` with the backup from ${dateOf(ask.savedAt)}` : ''}.
        </Confirm>
      )}
      {ask?.kind === 'reset' && (
        <Confirm
          title="Reset your progress?"
          action="Reset"
          onConfirm={resetProgress}
          onClose={close}
        >
          This clears your drills, marks, notes, your own questions, study sessions and mock
          interviews from this browser. Download a backup first to keep a copy.
        </Confirm>
      )}
      {ask?.kind === 'error' && (
        <Confirm title="Couldn’t restore" onClose={close}>
          {ask.message} Choose a file saved with Download backup.
        </Confirm>
      )}
    </>
  )
}

const dateOf = (iso: string) => {
  const d = new Date(iso)
  return isNaN(+d) ? 'an earlier date' : d.toLocaleDateString(undefined, { dateStyle: 'medium' })
}

// A small dialog over the page, like the question card's: a title, a line, and the action (or
// just OK when there's nothing to confirm). Deleting a study set or an own question asks with it.
export function Confirm({
  title,
  action,
  children,
  onConfirm,
  onClose,
}: {
  title: string
  action?: string
  children: ReactNode
  onConfirm?: () => void
  onClose: () => void
}) {
  return (
    <Modal label={title} onClose={onClose}>
      <div className="m-auto max-h-[calc(100dvh-32px)] w-[min(440px,calc(100vw-32px))] overflow-y-auto rounded-xl border border-card-border bg-surface p-5 shadow-lg">
        <div className="flex items-start gap-3">
          <h2 className="min-w-0 flex-1 pt-2.5 text-[16px] font-semibold text-ink-strong">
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
        <p className="mt-2 text-[14px] leading-normal text-card-body">{children}</p>
        <div className="mt-5 flex flex-wrap items-center justify-end gap-2">
          {action && (
            <button
              type="button"
              data-close
              className={cn(quietButton, 'min-h-11 px-4 text-[14px] font-medium text-ink')}
            >
              Cancel
            </button>
          )}
          <button
            type="button"
            autoFocus={!action}
            onClick={() => {
              onConfirm?.()
              onClose()
            }}
            className={cn(primaryButton, 'min-h-11 px-5 text-[14px]')}
          >
            {action ?? 'OK'}
          </button>
        </div>
      </div>
    </Modal>
  )
}
