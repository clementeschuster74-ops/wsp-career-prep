import { Trash2 } from 'lucide-react'
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import {
  BuildError,
  MAX_BUILT,
  buildSession,
  builtFor,
  builtLesson,
  builtSessions,
} from '@/data/built'
import { BUILT } from '@/data/builtSchema'
import { matchLessons } from '@/data/matching'
import { deleteBuilt, progressWriteGuard, saveBuilt, useProgress } from '@/data/progress'
import { sessionStatus } from '@/data/sessionStatus'
import { useRole } from '@/lib/role'
import { cn } from '@/lib/utils'
import { brandButton, quietButton } from '@/components/shared/buttons'
import { Confirm } from '@/components/report/ProgressMenu'
import { DialogCard } from '@/components/shared/Modal'
import { StatusIcon } from './CurriculumSections'

const label = 'block text-[13px] font-semibold text-ink-strong'
const field =
  'block w-full rounded-lg border border-control-border bg-surface px-3 text-[14px] text-ink placeholder:text-placeholder'
const cancelButton = cn(quietButton, 'min-h-11 px-4 text-[14px] font-medium text-ink')

// Study's "Build your own session" (docs/ai-session-builder.md). The student types a topic. What
// the curriculum or a session they already built covers is offered first, at no cost; otherwise the
// AI writes a session of concepts, each with one question, and it opens. Nothing is saved unless a
// whole session arrives, and a failure says so and leaves the topic in the box.
export function BuildSessionDialog({
  onClose,
  onOpen,
}: {
  onClose: () => void
  onOpen: (sessionId: string) => void
}) {
  const [topic, setTopic] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const id = useId()
  const role = useRole()
  const progress = useProgress()
  const request = useRef<AbortController | null>(null)
  useEffect(() => () => request.current?.abort(), [])
  const trimmed = topic.trim()
  const lessons = useMemo(() => matchLessons(trimmed), [trimmed])
  const existing = builtFor(trimmed, progress)
  const full = builtSessions(progress).length >= MAX_BUILT
  const open = (sessionId: string) => {
    onClose()
    onOpen(sessionId)
  }
  return (
    <DialogCard
      title="Build your own session"
      onClose={onClose}
      onSubmit={async () => {
        if (busy || !trimmed) return
        if (existing) return open(existing.id)
        if (full)
          return setError(
            `You have ${MAX_BUILT} sessions of your own, the most that are kept. Delete one under Your sessions to build another.`,
          )
        setBusy(true)
        setError('')
        request.current = new AbortController()
        // A build takes up to a minute; a reset meanwhile must not be undone by the save.
        const valid = progressWriteGuard()
        try {
          const built = await buildSession(trimmed, role, request.current.signal)
          if (!valid()) return onClose()
          open((await saveBuilt(trimmed, built)).id)
        } catch (e) {
          if (request.current?.signal.aborted) return
          setError(
            e instanceof BuildError || e instanceof Error
              ? e.message
              : 'This session couldn’t be built. Try again.',
          )
          setBusy(false)
        }
      }}
    >
      <p className="mt-1 text-[13px] leading-normal text-card-body">
        Describe what you want to learn. The AI writes a short session on it: a few concepts, each
        with a question to practice.
      </p>
      <label htmlFor={id} className={cn(label, 'mt-4')}>
        What would you like a session on?
      </label>
      <input
        id={id}
        type="text"
        value={topic}
        required
        maxLength={BUILT.topic}
        readOnly={busy}
        placeholder="e.g. sale-leaseback accounting"
        onChange={(e) => {
          setTopic(e.target.value)
          setError('')
        }}
        className={cn(field, 'mt-1.5 min-h-11')}
      />
      {/* What already covers it: one the student built, then the curriculum's closest sessions.
          Shown again with a failure, as the sessions to start instead. */}
      {(existing || lessons.length > 0) && !busy && (
        <div className="mt-4">
          <p className="text-[12.5px] text-card-body">
            {existing ? 'You already built this:' : 'This may already be covered:'}
          </p>
          <ul className="mt-1.5 divide-y divide-card-border overflow-hidden rounded-lg border border-card-border">
            {(existing
              ? [{ id: existing.id, title: existing.name, detail: 'Your session · Written by AI' }]
              : lessons.map((m) => ({
                  id: m.lesson.id,
                  title: m.lesson.title,
                  detail: `${m.section.title} · ${m.chapter}`,
                }))
            ).map((s) => (
              <li key={s.id}>
                <button
                  type="button"
                  onClick={() => open(s.id)}
                  className="flex min-h-11 w-full flex-col justify-center px-3 py-2 text-left hover:bg-row"
                >
                  <span className="text-[13.5px] font-medium break-words text-ink-strong">
                    {s.title}
                  </span>
                  <span className="text-[12px] break-words text-card-body">{s.detail}</span>
                </button>
              </li>
            ))}
          </ul>
        </div>
      )}
      {error && (
        <p role="alert" className="enter-fade mt-4 text-[13px] leading-snug text-weak">
          {error}
        </p>
      )}
      <div className="mt-5 flex flex-wrap justify-end gap-2">
        <button type="button" data-close className={cancelButton}>
          Cancel
        </button>
        <button
          type="submit"
          aria-disabled={busy || undefined}
          className={cn(
            brandButton,
            'min-h-11 px-5 text-[14px] font-semibold',
            busy && 'opacity-70',
          )}
        >
          {busy ? 'Building your session…' : existing ? 'Open session' : 'Build session'}
        </button>
      </div>
      <p aria-live="polite" className="sr-only">
        {busy ? 'Building your session. This can take up to a minute.' : ''}
      </p>
    </DialogCard>
  )
}

// The Study page's "Your sessions": what the student built, newest first, each opening like a
// curriculum session. Not shown until there is one. Deleting asks first, and takes the session's
// questions and conversations with it.
export function BuiltSessions({ onOpen }: { onOpen: (sessionId: string) => void }) {
  const progress = useProgress()
  const built = builtSessions(progress)
  const [deleting, setDeleting] = useState<string | null>(null)
  const doomed = built.find((b) => b.id === deleting)
  if (built.length === 0) return null
  return (
    <section aria-labelledby="built-sessions-title" className="mt-7">
      <div className="mb-4 flex min-h-6 flex-wrap items-baseline gap-x-3 gap-y-1">
        <h2 id="built-sessions-title" className="text-[15px] font-semibold text-ink-strong">
          Your sessions
        </h2>
        <p className="text-[12.5px] text-card-body">Written by AI from the topics you asked for</p>
      </div>
      <ul className="grid grid-cols-1 gap-3 min-[820px]:grid-cols-2">
        {built.map((b) => (
          <li
            key={b.id}
            className="flex items-center rounded-card border border-card-border bg-card transition-colors hover:border-card-border-hover"
          >
            <button
              type="button"
              onClick={() => onOpen(b.id)}
              className="flex min-h-[60px] min-w-0 flex-1 items-center gap-3 rounded-card p-4 text-left hover:bg-row"
            >
              <span className="min-w-0 flex-1 text-[15px] leading-snug font-medium break-words text-ink-strong">
                {b.name}
              </span>
              <StatusIcon status={sessionStatus(builtLesson(b), progress)} />
            </button>
            <button
              type="button"
              aria-label={`Delete ${b.name}`}
              onClick={() => setDeleting(b.id)}
              className="mr-2 flex size-11 shrink-0 items-center justify-center rounded-lg text-icon-muted hover:bg-row hover:text-ink-strong"
            >
              <Trash2 className="size-4" strokeWidth={2} />
            </button>
          </li>
        ))}
      </ul>
      {doomed && (
        <Confirm
          title={`Delete “${doomed.name}”?`}
          action="Delete"
          onConfirm={() => deleteBuilt(doomed.id)}
          onClose={() => setDeleting(null)}
        >
          The session goes, with its {doomed.items.length} AI-written{' '}
          {doomed.items.length === 1 ? 'question' : 'questions'} and your conversations in it.
        </Confirm>
      )}
    </section>
  )
}
