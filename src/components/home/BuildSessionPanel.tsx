import { ArrowRight } from 'lucide-react'
import { useEffect, useMemo, useRef, useState } from 'react'
import { matchLessons } from '@/data/matching'
import { smooth } from '@/lib/motion'
import { cn } from '@/lib/utils'
import { primaryButton, secondaryButton } from '@/components/shared/buttons'

export const BUILD_PANEL_ID = 'build-session-panel'

// Expands under the search row. Submitting opens a custom coaching session on the topic.
// While typing, curriculum sessions that may already cover it are suggested below the input.
// If one is a strong match, the first submit asks once whether to start it instead; submitting
// again (or "Build my own anyway") builds the custom session.
// `focusKey` changes every time the panel is asked to open, so it can scroll into view and
// take focus even when it is already open (e.g. from "Build a session on …" below the results).
export function BuildSessionPanel({
  open,
  topic,
  onTopicChange,
  focusKey,
  onStart,
  onOpenLesson,
}: {
  open: boolean
  topic: string
  onTopicChange: (topic: string) => void
  focusKey: number
  onStart: (topic: string) => void
  onOpenLesson: (lessonId: string) => void
}) {
  const sectionRef = useRef<HTMLElement>(null)
  const inputRef = useRef<HTMLInputElement>(null)
  const trimmed = topic.trim()
  const hasTopic = trimmed.length > 0
  const matches = useMemo(() => matchLessons(trimmed), [trimmed])
  const top = matches[0]
  // The topic we asked "start the existing session instead?" about. Editing the text clears it.
  const [confirmedFor, setConfirmedFor] = useState<string | null>(null)
  const confirming = !!top?.strong && confirmedFor === trimmed

  const submit = () => {
    if (!hasTopic) return
    if (top?.strong && !confirming) setConfirmedFor(trimmed)
    else onStart(trimmed)
  }

  useEffect(() => {
    if (!open || focusKey === 0) return
    sectionRef.current?.scrollIntoView?.({ behavior: smooth(), block: 'nearest' })
    inputRef.current?.focus({ preventScroll: true })
  }, [open, focusKey])

  return (
    <div
      id={BUILD_PANEL_ID}
      inert={!open}
      aria-hidden={!open}
      className={cn(
        'grid transition-[grid-template-rows] duration-200 ease-out',
        open ? 'grid-rows-[1fr]' : 'grid-rows-[0fr]',
      )}
    >
      <div className="overflow-hidden">
        <section ref={sectionRef} aria-labelledby="build-session-title" className="pt-7">
          <h2
            id="build-session-title"
            className="text-[15px] leading-6 font-semibold text-ink-strong"
          >
            Build your own session
          </h2>
          <p className="mt-1 text-[12.5px] leading-normal text-card-body">
            Describe anything you want to learn more about and we&apos;ll build a coaching session
            around it.
          </p>
          {/* Enter or the arrow submits. The arrow turns dark once there is something to send. */}
          <form
            onSubmit={(e) => {
              e.preventDefault()
              submit()
            }}
            className="mt-3 flex h-9 items-center rounded-lg border border-control-border bg-surface has-[input:focus-visible]:outline-2 has-[input:focus-visible]:outline-offset-3 has-[input:focus-visible]:outline-focus"
          >
            <input
              ref={inputRef}
              type="text"
              value={topic}
              onChange={(e) => onTopicChange(e.target.value)}
              placeholder="What would you like coaching on?"
              aria-label="What would you like coaching on?"
              className="h-full min-w-0 flex-1 bg-transparent px-3 text-[12.5px] text-ink placeholder:text-search-placeholder focus-visible:outline-none!"
            />
            <button
              type="submit"
              aria-label="Start session"
              disabled={!hasTopic}
              className={cn(
                'mr-1 flex size-[27px] shrink-0 items-center justify-center rounded-md transition-colors',
                hasTopic ? 'bg-ink-strong text-on-ink hover:bg-ink' : 'bg-tab text-icon-muted',
              )}
            >
              <ArrowRight className="size-[14px]" strokeWidth={2.25} />
            </button>
          </form>

          {confirming ? (
            <div role="alert" className="mt-3 rounded-lg border border-card-border bg-surface p-3">
              <p className="text-[13px] text-ink-strong">
                <span className="font-medium">&ldquo;{top.lesson.title}&rdquo;</span> already covers
                this.
              </p>
              <p className="mt-0.5 text-[12px] text-card-body">
                {top.section.title} · {top.chapter}
              </p>
              <div className="mt-3 flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => onOpenLesson(top.lesson.id)}
                  className={cn(primaryButton, 'min-h-8 px-3')}
                >
                  Start that session
                  <ArrowRight className="size-3.5" strokeWidth={2.25} />
                </button>
                <button
                  type="button"
                  onClick={() => onStart(trimmed)}
                  className={cn(secondaryButton, 'min-h-8 px-3 font-medium text-ink-strong')}
                >
                  Build my own anyway
                </button>
                <span className="text-[11.5px] text-card-body">or press Enter again</span>
              </div>
            </div>
          ) : (
            matches.length > 0 && (
              <div className="mt-3">
                <p className="text-[12px] text-card-body">This may already be covered:</p>
                <ul className="mt-1.5 divide-y divide-card-border overflow-hidden rounded-lg border border-card-border bg-surface">
                  {matches.map((m) => (
                    <li key={m.lesson.id}>
                      <button
                        type="button"
                        onClick={() => onOpenLesson(m.lesson.id)}
                        className="group flex w-full items-center gap-3 px-3 py-2 text-left hover:bg-row"
                      >
                        <span className="min-w-0 flex-1">
                          <span className="block text-[13px] font-medium break-words text-ink-strong">
                            {m.lesson.title}
                          </span>
                          <span className="block text-[11.5px] break-words text-card-body">
                            {m.section.title} · {m.chapter}
                          </span>
                        </span>
                        <span className="flex shrink-0 items-center gap-1 text-[12px] text-card-body group-hover:text-ink-strong">
                          Start
                          <ArrowRight className="size-3.5" strokeWidth={2} />
                        </span>
                      </button>
                    </li>
                  ))}
                </ul>
              </div>
            )
          )}
        </section>
      </div>
    </div>
  )
}
