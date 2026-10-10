import { ArrowRight } from 'lucide-react'
import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import wspLogo from '@/assets/wsp-logo.svg'
import wspLogoDark from '@/assets/wsp-logo-dark.svg'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import { cleanName, setLearner, useLearner } from '@/lib/learner'
import { play } from '@/lib/motion'
import { currentUrl } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn } from '@/lib/utils'

// A landing moment before the app, once per browser session, when it opens on Progress (a deep
// link or a reload mid-task goes straight in). The very first time it asks what to call the
// student; after that it welcomes them back by name. The name can be changed here.
const SEEN = 'welcomed'

function welcomeDue() {
  try {
    if (sessionStorage.getItem(SEEN)) return false
  } catch {
    // Storage can be blocked; then it shows on each landing.
  }
  return ['/', PAGE_PATH['report-card']].includes(currentUrl().pathname)
}

export function Welcome({ children }: { children: ReactNode }) {
  const [due, setDue] = useState(welcomeDue)
  const enter = () => {
    try {
      sessionStorage.setItem(SEEN, '1')
    } catch {
      // The app still opens; it may welcome again on the next landing.
    }
    setDue(false)
  }
  return due ? <WelcomeScreen onEnter={enter} /> : children
}

function WelcomeScreen({ onEnter }: { onEnter: () => void }) {
  const { name, declined } = useLearner()
  const [editing, setEditing] = useState(false)
  const [draft, setDraft] = useState(name)
  const asking = editing || (!name && !declined)
  const screen = useRef<HTMLElement>(null)
  // One calm fade in (none under reduced motion).
  useLayoutEffect(() => play(screen.current, [{ opacity: 0 }, { opacity: 1 }], 'disclosure'), [])
  // Back from changing the name keeps the greeting; a first Skip is remembered, then it goes in.
  const back = () => {
    if (editing) return setEditing(false)
    setLearner({ name: '', declined: true })
    onEnter()
  }
  // Escape skips or goes back; on the greeting, Enter and Escape both go in.
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.defaultPrevented || e.isComposing) return
      if (e.key === 'Escape') {
        e.preventDefault()
        if (asking) back()
        else onEnter()
      } else if (e.key === 'Enter' && !asking && !(e.target as Element).closest?.('button')) {
        onEnter()
      }
    }
    document.addEventListener('keydown', onKeyDown)
    return () => document.removeEventListener('keydown', onKeyDown)
  })
  const subline = 'text-[clamp(19px,2.2vw,24px)] leading-snug tracking-[-0.015em]'
  const button = 'min-h-12 px-6 text-[15px]'
  return (
    <main ref={screen} className="flex min-h-dvh flex-col bg-page px-4 py-7 sm:px-8">
      <div className="mx-auto flex w-full max-w-[760px] flex-1 flex-col">
        <img src={wspLogo} alt="Wall Street Prep" className="h-5 w-fit dark:hidden" />
        <img src={wspLogoDark} alt="Wall Street Prep" className="hidden h-5 w-fit dark:block" />
        <div className="my-auto py-16">
          <h1 className="text-[clamp(52px,10vw,104px)] leading-[1.02] font-semibold tracking-[-0.045em] text-balance break-words text-ink-strong">
            {asking && !editing ? 'Welcome.' : `Welcome back${name ? `, ${name}` : ''}.`}
          </h1>
          {asking ? (
            <form
              className="mt-8"
              onSubmit={(e) => {
                e.preventDefault()
                if (!cleanName(draft)) return
                setLearner({ name: cleanName(draft), declined: false })
                onEnter()
              }}
            >
              <label htmlFor="learner-name" className={cn(subline, 'block text-card-body')}>
                What should we call you?
              </label>
              <div className="mt-5 flex flex-wrap items-center gap-3">
                <input
                  id="learner-name"
                  type="text"
                  autoComplete="given-name"
                  maxLength={24}
                  aria-describedby="learner-name-hint"
                  autoFocus
                  value={draft}
                  onChange={(e) => setDraft(e.target.value)}
                  className="h-12 w-72 max-w-full rounded-lg border border-control-border bg-surface px-4 text-[18px] text-ink-strong"
                />
                <button
                  type="submit"
                  disabled={!cleanName(draft)}
                  className={cn(primaryButton, button)}
                >
                  Continue
                </button>
                <button type="button" onClick={back} className={cn(quietButton, button)}>
                  {editing ? 'Cancel' : 'Skip'}
                </button>
              </div>
              <p id="learner-name-hint" className="mt-3 text-[13px] text-muted">
                Saved on this device only.
              </p>
            </form>
          ) : (
            <>
              <p className={cn(subline, 'mt-5 text-card-body')}>Ready to get started?</p>
              <div className="mt-8 flex flex-wrap items-center gap-3">
                <button
                  type="button"
                  autoFocus
                  onClick={onEnter}
                  className={cn(primaryButton, button, 'gap-2')}
                >
                  Let’s go
                  <ArrowRight className="size-4" strokeWidth={2} />
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setDraft(name)
                    setEditing(true)
                  }}
                  className={cn(quietButton, button)}
                >
                  {name ? 'Change name' : 'Add your name'}
                </button>
              </div>
            </>
          )}
        </div>
      </div>
    </main>
  )
}
