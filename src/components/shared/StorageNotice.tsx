import { useState } from 'react'
import { useStorageFailed } from '@/data/progress'
import { downloadBackup } from '@/lib/backupFile'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import { cn } from '@/lib/utils'

// Shown when this browser won't save the student's study progress (storage full or blocked): what
// is new since is only in this tab, so it says so and offers a backup file to keep it. A card over
// the foot of the window, so it never pushes the page it sits on; dismissed, it stays away for the
// tab. The backup holds the study progress only, which is all the notice speaks of. It centers with
// ms-auto me-auto, not mx-auto: index.css gives a direct child of the workspace that carries
// mx-auto the 1120px page column, over any max-width of its own.
export function StorageNotice() {
  const failed = useStorageFailed()
  const [dismissed, setDismissed] = useState(false)
  if (!failed || dismissed) return null
  return (
    <div
      role="alert"
      className="fixed right-[max(1rem,env(safe-area-inset-right))] bottom-[max(1rem,env(safe-area-inset-bottom))] left-[max(1rem,env(safe-area-inset-left))] z-50 ms-auto me-auto flex max-h-[calc(100dvh-2rem)] max-w-[560px] flex-col gap-3 overflow-y-auto rounded-xl border border-card-border bg-surface p-4 text-[14px] text-ink-strong shadow-lg"
    >
      <p>
        Your study progress isn’t being saved in this browser. Closing or reloading this tab loses
        what’s new. Download a backup now; you can restore it from Progress later.
      </p>
      <div className="flex flex-wrap items-center gap-2">
        <button
          type="button"
          onClick={downloadBackup}
          className={cn(primaryButton, 'min-h-11 px-5 text-[14px]')}
        >
          Download backup
        </button>
        <button
          type="button"
          onClick={() => setDismissed(true)}
          className={cn(quietButton, 'min-h-11 px-4 text-[14px] font-medium text-ink')}
        >
          Dismiss
        </button>
      </div>
    </div>
  )
}
