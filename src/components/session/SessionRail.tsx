import { MessageSquarePlus, X } from 'lucide-react'
import { useRef } from 'react'
import type { Conversation } from '@/data/progress'
import type { SessionStatus, SyllabusItem } from '@/data/syllabus'
import { exit, useIndicator } from '@/lib/motion'
import { cn } from '@/lib/utils'

type Props = {
  syllabus: SyllabusItem[]
  status: Record<string, SessionStatus>
  // The concept the tutor is on.
  current: string | null
  // This session's saved conversations, newest first, and the one open.
  conversations: Conversation[]
  open: string
  onOpenConversation: (id: string) => void
  // Starts a new conversation (concept standings stay); offered once this one has started.
  onNewConversation?: () => void
}

const date = (t: number) =>
  new Date(t).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })

// "In this session": how the session's concepts stand, in order, and its conversations. A right
// rail on wide screens; below that, a "Concept X of Y" button in the breadcrumb bar opens the same
// content as a sheet (a bottom sheet on phones).
export function SessionRail(props: Props) {
  return (
    <aside className="study-rail" aria-labelledby="study-rail-title">
      <RailContent {...props} titleId="study-rail-title" />
    </aside>
  )
}

export function SessionSheetButton(props: Props) {
  const sheet = useRef<HTMLDialogElement>(null)
  const { syllabus, status, current } = props
  const at = syllabus.findIndex((i) => i.id === current)
  const n = at >= 0 ? at + 1 : Math.min(syllabus.length, understoodOf(syllabus, status) + 1)
  // The close button, the backdrop and Escape play its slide out; picking an action closes it at once.
  const close = () =>
    exit(sheet.current, () => {
      sheet.current?.close()
      sheet.current?.removeAttribute('data-closing')
    })
  return (
    <>
      <button
        type="button"
        className="study-sheet-button"
        aria-haspopup="dialog"
        onClick={() => sheet.current?.showModal()}
      >
        <span className="max-[430px]:sr-only">Concept</span> {n} of {syllabus.length}
      </button>
      {/* A native modal dialog: focus stays inside, Escape closes it, focus returns. */}
      <dialog
        ref={sheet}
        className="study-sheet"
        aria-labelledby="study-sheet-title"
        onClick={(event) => event.target === sheet.current && close()}
        onCancel={(event) => {
          event.preventDefault()
          close()
        }}
      >
        <div className="study-sheet-body">
          <button type="button" className="study-sheet-close" aria-label="Close" onClick={close}>
            <X className="size-5" strokeWidth={1.75} aria-hidden="true" />
          </button>
          <RailContent
            {...props}
            titleId="study-sheet-title"
            onOpenConversation={(id) => {
              sheet.current?.close()
              props.onOpenConversation(id)
            }}
            onNewConversation={
              props.onNewConversation &&
              (() => {
                sheet.current?.close()
                props.onNewConversation!()
              })
            }
          />
        </div>
      </dialog>
    </>
  )
}

const understoodOf = (syllabus: SyllabusItem[], status: Record<string, SessionStatus>) =>
  syllabus.filter((i) => status[i.id] === 'understood').length

function RailContent({
  syllabus,
  status,
  current,
  conversations,
  open,
  onOpenConversation,
  onNewConversation,
  titleId,
}: Props & { titleId: string }) {
  const understood = understoodOf(syllabus, status)
  const shaky = syllabus.filter((i) => status[i.id] === 'shaky').length
  const started = conversations.at(-1)?.startedAt
  // The current concept's highlight slides to the next one as the tutor moves on.
  const nowId = syllabus.find((i) => i.id === current && status[i.id] !== 'understood')?.id
  const list = useIndicator<HTMLOListElement>(nowId, "[aria-current='step']")
  return (
    <div className="flex min-h-full flex-col gap-4">
      <div>
        <h2 id={titleId} className="text-[15px] font-semibold text-ink-strong">
          In this session
        </h2>
        <p className="mt-1.5 text-[12.5px] text-card-body">
          {understood} of {syllabus.length} understood{shaky > 0 && ` · ${shaky} shaky`}
        </p>
        <span className="study-meter mt-2" aria-hidden="true">
          <span style={{ width: `${(100 * understood) / (syllabus.length || 1)}%` }} />
        </span>
      </div>
      <ol
        ref={list}
        className="slide-indicator flex flex-col gap-0.5 before:rounded-lg before:bg-row"
      >
        {syllabus.map((item) => {
          const now = item.id === nowId
          const state = now ? 'current' : (status[item.id] ?? 'not-started')
          return (
            <li
              key={item.id}
              className="flex items-start gap-2.5 rounded-lg px-2.5 py-2"
              aria-current={now ? 'step' : undefined}
            >
              {/* Keyed on its state, so a change (to understood, or shaky) crossfades in. */}
              <ConceptMark key={state} state={state} />
              <span className="min-w-0">
                <span
                  className={cn(
                    'block text-[13.5px] leading-[1.35]',
                    now ? 'font-semibold text-ink-strong' : 'text-ink',
                  )}
                >
                  {item.title}
                </span>
                {now && (
                  <span className="mt-1 block text-[12.5px] leading-[1.45] text-card-body">
                    {item.goal}
                  </span>
                )}
                {state === 'shaky' && (
                  <span className="mt-0.5 block text-[12px] text-shaky">
                    Shaky, we’ll come back to it
                  </span>
                )}
              </span>
            </li>
          )
        })}
      </ol>
      {(started !== undefined || onNewConversation) && (
        <div className="mt-auto flex flex-col gap-2 border-t border-card-border pt-3.5">
          {started !== undefined && (
            <>
              <p className="text-[12.5px] text-card-body">
                Started {date(started)} · {conversations.length}{' '}
                {conversations.length === 1 ? 'conversation' : 'conversations'}
              </p>
              {conversations.length > 1 && (
                <ul className="-mx-2">
                  {conversations.map((c) => (
                    <li key={c.id}>
                      <button
                        type="button"
                        className="study-rail-convo"
                        aria-current={c.id === open ? 'true' : undefined}
                        onClick={() => c.id !== open && onOpenConversation(c.id)}
                      >
                        <span>{date(c.updatedAt)}</span>
                        <span className="text-card-body">
                          {c.messages.length} {c.messages.length === 1 ? 'message' : 'messages'}
                          {c.id === open && ' · open'}
                        </span>
                      </button>
                    </li>
                  ))}
                </ul>
              )}
            </>
          )}
          {onNewConversation && (
            <button type="button" className="study-rail-new" onClick={onNewConversation}>
              <MessageSquarePlus className="size-4" strokeWidth={1.75} aria-hidden="true" />
              New conversation
            </button>
          )}
        </div>
      )}
    </div>
  )
}

// One concept's state: understood (filled check), shaky (half-filled), current (ring with a dot),
// not started (ring). Each is named for screen readers.
function ConceptMark({ state }: { state: SessionStatus | 'current' | 'not-started' }) {
  const label = {
    understood: 'Understood',
    shaky: 'Shaky',
    current: 'Current',
    'not-started': 'Not started',
  }[state]
  return (
    <svg
      viewBox="0 0 16 16"
      className={cn(
        'enter-fade mt-0.5 size-4 shrink-0',
        state === 'understood'
          ? 'text-progress'
          : state === 'current'
            ? 'text-brand'
            : state === 'shaky'
              ? 'text-shaky'
              : 'text-icon-faint',
      )}
      role="img"
      aria-label={label}
    >
      {state === 'understood' ? (
        <>
          <circle cx="8" cy="8" r="7.5" fill="currentColor" />
          <path
            d="m5 8.2 2 2 4-4.2"
            fill="none"
            stroke="var(--color-surface)"
            strokeWidth="1.75"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </>
      ) : (
        <>
          <circle cx="8" cy="8" r="6.75" fill="none" stroke="currentColor" strokeWidth="1.5" />
          {state === 'shaky' && <path d="M8 1.25a6.75 6.75 0 0 1 0 13.5z" fill="currentColor" />}
          {state === 'current' && <circle cx="8" cy="8" r="3" fill="currentColor" />}
        </>
      )}
    </svg>
  )
}
