import { useState } from 'react'
import { backupText, discardUnreadableCopy, unreadableCopy, useSaveFailed } from '@/data/progress'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import { cn } from '@/lib/utils'

// Says when progress can't be saved in this browser (storage full or blocked) or saved progress
// couldn't be read, each with a way to keep it as a file. Nothing shows otherwise. It sits at the
// top, under the phone's top bar, clear of every composer and the phone's bottom bar, and covers
// nothing it would block: it isn't a dialog.
const DISMISSED = 'question-progress-unreadable-dismissed'
const today = () => new Date().toISOString().slice(0, 10)

function saveFile(text: string, name: string, type: string) {
  const url = URL.createObjectURL(new Blob([text], { type }))
  const a = document.createElement('a')
  a.href = url
  a.download = name
  // Attached while clicked and revoked later: Safari and some Firefox builds lose the file otherwise
  document.body.appendChild(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 1000)
}

function dismissedThisVisit() {
  try {
    return sessionStorage.getItem(DISMISSED) === '1'
  } catch {
    return false
  }
}

const notice =
  'pointer-events-auto rounded-xl border border-card-border bg-surface p-3.5 text-[13.5px] leading-snug text-ink shadow-lg'
const action = cn(primaryButton, 'min-h-11 px-4 whitespace-normal')
const quiet = cn(quietButton, 'min-h-11 px-4 font-medium')

export function SaveNotice() {
  const failed = useSaveFailed()
  const [copy, setCopy] = useState(() => (dismissedThisVisit() ? null : unreadableCopy()))
  // Hidden until saving works again; the next failure shows it again.
  const [hidden, setHidden] = useState(false)
  if (!failed && hidden) setHidden(false)
  const unsaved = failed && !hidden
  if (!unsaved && !copy) return null
  const dismiss = () => {
    try {
      sessionStorage.setItem(DISMISSED, '1')
    } catch {
      // Storage is blocked: it stays hidden until the page reloads.
    }
    setCopy(null)
  }
  return (
    <div className="pointer-events-none fixed inset-x-4 top-4 z-50 mx-auto flex max-w-[520px] flex-col gap-2 max-[900px]:top-[calc(68px+env(safe-area-inset-top))]">
      {unsaved && (
        <div role="alert" className={notice}>
          <p>
            Your latest changes aren’t saved in this browser. Its storage is full or blocked.
            Download a backup to keep them.
          </p>
          <div className="mt-2.5 flex flex-wrap items-center gap-2">
            <button
              type="button"
              className={action}
              onClick={() =>
                saveFile(
                  backupText(),
                  `wall-street-prep-interview-progress-${today()}.json`,
                  'application/json',
                )
              }
            >
              Download backup
            </button>
            <button type="button" className={quiet} onClick={() => setHidden(true)}>
              Hide
            </button>
          </div>
        </div>
      )}
      {copy && (
        <div role="alert" className={notice}>
          <p>
            Saved progress in this browser couldn’t be read, so this is a fresh start. A copy of the
            unreadable data was kept.
          </p>
          <div className="mt-2.5 flex flex-wrap items-center gap-2">
            <button
              type="button"
              className={action}
              onClick={() => {
                saveFile(copy, `wall-street-prep-unreadable-progress-${today()}.txt`, 'text/plain')
                discardUnreadableCopy()
                setCopy(null)
              }}
            >
              Download the copy
            </button>
            <button type="button" className={quiet} onClick={dismiss}>
              Dismiss
            </button>
          </div>
        </div>
      )}
    </div>
  )
}
