import { Award, X } from 'lucide-react'
import { useEffect, useState } from 'react'
import { awardBadges, useProgress } from '@/data/progress'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { ACHIEVEMENTS_PATH } from '@/lib/routes'

// Watches progress for newly earned achievements (data/badges), records them, and says so once in
// a small toast at the top right (under the phone's top bar), clear of every composer and Next
// button, that opens the list. The checks read the question data, so they load on demand;
// several at once (a first visit with progress already made) get one toast for all.
export function BadgeWatcher() {
  const progress = useProgress()
  const role = useRole()
  const [toast, setToast] = useState<string | null>(null)
  useEffect(() => {
    let live = true
    void import('@/data/badges').then(({ newlyEarned, badgesFor }) => {
      if (!live) return
      const fresh = newlyEarned(progress, role)
      if (!fresh.length) return
      awardBadges(fresh)
      const names = badgesFor(role, progress)
        .filter((b) => fresh.includes(b.id))
        .map((b) => b.name)
      setToast(
        names.length === 1
          ? `Achievement earned: ${names[0]}`
          : `${names.length} achievements earned`,
      )
    })
    return () => {
      live = false
    }
  }, [progress, role])
  useEffect(() => {
    if (!toast) return
    const t = setTimeout(() => setToast(null), 6000)
    return () => clearTimeout(t)
  }, [toast])
  // The live region stays mounted and empty until a toast comes, so a screen reader announces
  // the text when it is added.
  return (
    <div aria-live="polite">
      {toast && (
        <div className="enter-fade fixed top-4 right-5 z-50 flex max-w-[calc(100vw-40px)] items-center gap-2.5 rounded-xl bg-ink-strong py-2 pr-2 pl-3.5 text-[13px] text-on-ink shadow-lg max-[900px]:top-[calc(68px+env(safe-area-inset-top))]">
          <Award aria-hidden="true" className="size-4 shrink-0" strokeWidth={2} />
          <button
            type="button"
            onClick={() => {
              setToast(null)
              navigate(ACHIEVEMENTS_PATH)
            }}
            className="min-h-8 min-w-0 truncate text-left font-medium hover:underline"
          >
            {toast}
          </button>
          <button
            type="button"
            aria-label="Dismiss"
            onClick={() => setToast(null)}
            className="touch-target flex size-8 shrink-0 items-center justify-center rounded-full hover:bg-on-ink/15"
          >
            <X className="size-3.5" strokeWidth={2} />
          </button>
        </div>
      )}
    </div>
  )
}
