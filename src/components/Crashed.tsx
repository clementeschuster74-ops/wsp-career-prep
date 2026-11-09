import { primaryButton, quietButton, secondaryButton } from '@/components/shared/buttons'
import { useStorageFailed } from '@/data/progress'
import { downloadBackup } from '@/lib/backupFile'
import { fileMode } from '@/lib/router'
import { cn } from '@/lib/utils'

// In place of a blank page when the app hits an error it can't get past (main.tsx): what happened,
// the way back, and the error's own words, so it can be reported. When this browser wasn't saving
// the student's progress, leaving the page would lose what's new, so it says so and offers the
// backup first.
export function Crashed({ error }: { error: unknown }) {
  const unsaved = useStorageFailed()
  // Where the router keeps the address: in the hash for the single file, else in the path
  const hash = fileMode()
  const detail = error instanceof Error ? error.message : String(error)
  return (
    <main className="grid min-h-dvh place-items-center bg-page px-4 py-10">
      <div className="w-full max-w-[440px]">
        <h1 className="text-[28px] leading-tight font-semibold tracking-tight text-ink-strong">
          Something went wrong
        </h1>
        <p className="mt-2 text-[15px] leading-normal text-card-body">
          {unsaved
            ? 'Your latest progress isn’t saved in this browser, and reloading or going Home loses it. Download a backup first.'
            : 'Reload to carry on. Your progress is saved on this device.'}
        </p>
        <div className="mt-6 flex flex-wrap items-center gap-3">
          {unsaved && (
            <button
              type="button"
              onClick={downloadBackup}
              className={cn(secondaryButton, 'min-h-11 px-5 text-[15px]')}
            >
              Download backup
            </button>
          )}
          <button
            type="button"
            onClick={() => location.reload()}
            className={cn(primaryButton, 'min-h-11 px-5 text-[15px]')}
          >
            Reload
          </button>
          {/* A page that crashes on its own address would crash again on reload */}
          <a
            href={hash ? '#/home' : '/home'}
            // The hash changes the address without reloading the page
            onClick={() => hash && setTimeout(() => location.reload())}
            className={cn(quietButton, 'min-h-11 px-5 text-[15px] font-medium text-ink')}
          >
            Go to Home
          </a>
        </div>
        <p className="mt-8 text-[13px] leading-normal break-words text-card-body">{detail}</p>
      </div>
    </main>
  )
}
