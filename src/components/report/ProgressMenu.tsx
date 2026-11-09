import { Download, RotateCcw, Upload } from 'lucide-react'
import { useRef, useState, type ReactNode } from 'react'
import {
  MAX_BACKUP,
  readBackup,
  replaceProgressSaved,
  resetProgress,
  storageFailed,
  type Progress,
} from '@/data/progress'
import { downloadBackup, restoreStores } from '@/lib/backupFile'
import { ActionMenu } from '@/components/shared/ActionMenu'
import { DialogCard } from '@/components/shared/Modal'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import { cn } from '@/lib/utils'

type Ask =
  | { kind: 'restore'; progress: Progress; savedAt?: string; stores?: Record<string, string> }
  | { kind: 'reset' }
  | { kind: 'error'; message: string }

// "…" beside the role on Progress: everything is saved only in this browser, so the student can
// download it as a file, restore it from one (here or on another device), or start over. Restore
// and Reset replace what's here, so each asks first; a file that isn't a backup says so. The chosen
// file is read once, when it's chosen: confirming restores what that read found.
export function ProgressMenu() {
  const [ask, setAsk] = useState<Ask | null>(null)
  const fileRef = useRef<HTMLInputElement>(null)
  const choose = async (file: File | undefined) => {
    if (!file) return
    try {
      // Checked before reading it, so a huge file is never loaded. A character takes up to three
      // bytes of UTF-8, so a file over three times readBackup's limit is surely too large.
      if (file.size > 3 * MAX_BACKUP) throw new Error('This file is too large to be a backup.')
      const { progress, savedAt, stores } = readBackup(await file.text())
      setAsk({ kind: 'restore', progress, savedAt, stores })
    } catch (e) {
      setAsk({
        kind: 'error',
        message: `${(e as Error).message} Choose a file saved with Download backup.`,
      })
    }
  }
  const close = () => setAsk(null)
  return (
    <>
      <ActionMenu
        label="Progress actions"
        className="text-icon-muted hover:text-ink-strong"
        actions={[
          { icon: Download, label: 'Download backup', onSelect: downloadBackup },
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
          onConfirm={async () => {
            await replaceProgressSaved(ask.progress)
            // The other stores are read when the page loads, so it reloads once they're back. Not
            // when the progress itself couldn't be saved: a reload would lose it (the storage
            // notice offers a backup instead).
            if (!ask.stores || storageFailed()) return
            if (restoreStores(ask.stores)) location.reload()
            else
              setAsk({
                kind: 'error',
                message:
                  'Your progress is restored, but this browser wouldn’t save your Applications, goals, role and name.',
              })
          }}
          onClose={close}
        >
          It replaces the progress saved in this browser
          {ask.savedAt ? ` with the backup from ${dateOf(ask.savedAt)}` : ''}.
          {ask.stores ? ' Your Applications, goals, role and name are replaced too.' : ''}
        </Confirm>
      )}
      {ask?.kind === 'reset' && (
        <Confirm
          title="Reset your progress?"
          action="Reset"
          onConfirm={resetProgress}
          onClose={close}
        >
          This clears your drills, marks, notes, your own questions, study sets and sessions, mock
          interviews, Brain Teaser results, placement test, study plan and achievements from this
          browser. Download a backup first to keep a copy.
        </Confirm>
      )}
      {ask?.kind === 'error' && (
        <Confirm title="Couldn’t restore" onClose={close}>
          {ask.message}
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
    <DialogCard title={title} width={440} onClose={onClose}>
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
    </DialogCard>
  )
}
