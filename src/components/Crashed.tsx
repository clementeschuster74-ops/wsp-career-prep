import { primaryButton } from '@/components/shared/buttons'
import { cn } from '@/lib/utils'

// In place of a blank page when the app hits an error it can't get past (main.tsx): what happened,
// the way back, and the error's own words, so it can be reported.
export function Crashed({ error }: { error: unknown }) {
  const detail = error instanceof Error ? error.message : String(error)
  return (
    <main className="grid min-h-dvh place-items-center bg-page px-4 py-10">
      <div className="w-full max-w-[440px]">
        <h1 className="text-[28px] leading-tight font-semibold tracking-tight text-ink-strong">
          Something went wrong
        </h1>
        <p className="mt-2 text-[15px] leading-normal text-card-body">
          Reload to carry on. Your progress is saved on this device.
        </p>
        <button
          type="button"
          onClick={() => location.reload()}
          className={cn(primaryButton, 'mt-6 min-h-11 px-5 text-[15px]')}
        >
          Reload
        </button>
        <p className="mt-8 text-[13px] leading-normal break-words text-card-body">{detail}</p>
      </div>
    </main>
  )
}
