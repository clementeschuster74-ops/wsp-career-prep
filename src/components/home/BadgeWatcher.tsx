import { Award, X } from 'lucide-react'
import { useEffect, useState } from 'react'
import type { Badge } from '@/data/badges'
import { awardBadges, useProgress } from '@/data/progress'
import { useRole } from '@/lib/role'
import { navigate, useLocation } from '@/lib/router'
import { ACHIEVEMENTS_PATH, PAGE_PATH } from '@/lib/routes'
import { lazyPage } from '@/lib/lazyPage'

// The emblems are a file of their own, with the achievements: asked for when a badge is earned.
// Its place in the toast is kept, so the text doesn't move when it arrives.
const BadgeEmblem = lazyPage(() => import('./BadgeEmblem').then((m) => m.BadgeEmblem), true)

// Watches progress for newly earned achievements (data/badges), records them, and says so once in
// a small toast at the top right (under the phone's top bar), clear of every composer and Next
// button, that opens the list. The checks read the question data, so they load on demand;
// several at once (a first visit with progress already made) get one toast for all.
export function BadgeWatcher() {
  const progress = useProgress()
  const role = useRole()
  const { path } = useLocation()
  // The toast's text, and the badge when it's just one (its emblem shows)
  const [toast, setToast] = useState<{ text: string; badge?: Badge } | null>(null)
  // A running mock saves each answer as a drill; a badge then would give away a score the mock
  // shows only at the end, so they wait for its results (or for the student to leave). Only that
  // is read from the address: the checks pass over every drill, and ran on each page opened.
  const mock = `${PAGE_PATH['mock-interviews']}/`
  const held = path.startsWith(mock) && progress.mocks[path.slice(mock.length)]?.done === false
  useEffect(() => {
    if (held) return
    let live = true
    void import('@/data/badges').then(({ newlyEarned, badgesFor }) => {
      if (!live) return
      const fresh = newlyEarned(progress, role)
      if (!fresh.length) return
      awardBadges(fresh)
      const won = badgesFor(role, progress).filter((b) => fresh.includes(b.id))
      setToast(
        won.length === 1
          ? { text: `Achievement earned: ${won[0].name}`, badge: won[0] }
          : { text: `${won.length} achievements earned` },
      )
    })
    return () => {
      live = false
    }
  }, [progress, role, held])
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
        <div className="enter-fade fixed top-4 right-5 z-50 flex max-w-[calc(100vw-40px)] items-center gap-2.5 rounded-xl bg-ink-strong py-1 pr-1 pl-3.5 text-[13px] text-on-ink shadow-lg max-[900px]:top-[calc(68px+env(safe-area-inset-top))]">
          {toast.badge ? (
            <span className="flex w-6 shrink-0">
              <BadgeEmblem id={toast.badge.id} kind={toast.badge.kind} earned size={24} />
            </span>
          ) : (
            <Award aria-hidden="true" className="size-4 shrink-0" strokeWidth={2} />
          )}
          <button
            type="button"
            onClick={() => {
              setToast(null)
              navigate(ACHIEVEMENTS_PATH)
            }}
            className="min-h-11 min-w-0 py-2 text-left font-medium break-words hover:underline"
          >
            {toast.text}
          </button>
          <button
            type="button"
            aria-label="Dismiss"
            onClick={() => setToast(null)}
            className="flex size-11 shrink-0 items-center justify-center rounded-lg hover:bg-on-ink/15"
          >
            <X className="size-3.5" strokeWidth={2} />
          </button>
        </div>
      )}
    </div>
  )
}
