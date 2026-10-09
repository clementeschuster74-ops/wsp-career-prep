import { BookOpen, MessageSquare, MessageSquareText, MessagesSquare, Search, X } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { useCoachChats } from '@/data/coachChats'
import { searchChats, searchHistory, searchMocks } from '@/data/historySearch'
import { mockTitle, originLabel, useProgress, type Conversation } from '@/data/progress'
import { cn } from '@/lib/utils'
import { Modal } from '@/components/shared/Modal'

// Search across the student's history (⌘K or the sidebar's Search): study sessions by title and
// saved conversations by what was said, grouped by session; mock interviews by their transcripts;
// Coach chats by title. Arrow keys move, Enter opens, Escape closes. A study conversation opens at
// the matching message.
export function SearchDialog({
  onOpenSession,
  onOpenConversation,
  onOpenMock,
  onOpenChat,
  onClose,
}: {
  onOpenSession: (lessonId: string) => void
  onOpenConversation: (lessonId: string, id: string, at: number) => void
  onOpenMock: (id: string) => void
  onOpenChat: (id: string) => void
  onClose: () => void
}) {
  const progress = useProgress()
  const [query, setQuery] = useState('')
  const [active, setActive] = useState(0)
  const results = searchHistory(query, progress.conversations)
  const mocks = searchMocks(query, progress.mocks)
  const chats = searchChats(query, useCoachChats())
  // One flat list of what can be opened, in the order shown.
  const items = results
    .flatMap((r) => [
      { key: r.lesson.id, open: () => onOpenSession(r.lesson.id) },
      ...r.conversations.map((h) => ({
        key: `${h.conversation.id}`,
        open: () => onOpenConversation(r.lesson.id, h.conversation.id, h.at),
      })),
    ])
    .concat(mocks.map((h) => ({ key: h.mock.id, open: () => onOpenMock(h.mock.id) })))
    .concat(chats.map((c) => ({ key: c.id, open: () => onOpenChat(c.id) })))
  const listRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    listRef.current
      ?.querySelector(`[data-item="${active}"]`)
      ?.scrollIntoView?.({ block: 'nearest' })
  }, [active])

  let n = -1
  return (
    <Modal
      label="Search your study history"
      className="justify-center px-4 pt-[12vh]"
      onClose={onClose}
    >
      <div className="flex max-h-[70vh] w-full max-w-[600px] flex-col overflow-hidden rounded-xl border border-card-border bg-surface shadow-2xl">
        <label className="flex h-12 shrink-0 items-center gap-2.5 border-b border-card-border px-4">
          <Search className="size-4 shrink-0 text-search-icon" strokeWidth={2} />
          <input
            aria-label="Search"
            value={query}
            onChange={(e) => {
              setQuery(e.target.value)
              setActive(0)
            }}
            onKeyDown={(e) => {
              if (e.key === 'ArrowDown') {
                e.preventDefault()
                setActive((a) => Math.min(a + 1, items.length - 1))
              } else if (e.key === 'ArrowUp') {
                e.preventDefault()
                setActive((a) => Math.max(a - 1, 0))
              } else if (e.key === 'Enter') items[active]?.open()
            }}
            placeholder="Search your study sessions, mock interviews and chats…"
            className="h-full min-w-0 flex-1 bg-transparent text-[14px] text-ink outline-none placeholder:text-search-placeholder"
          />
          <button
            type="button"
            aria-label="Close search"
            onClick={onClose}
            className="-mr-3 flex size-11 shrink-0 items-center justify-center rounded-lg text-muted hover:bg-row hover:text-ink"
          >
            <X size={18} aria-hidden="true" />
          </button>
        </label>

        <div ref={listRef} className="min-h-0 flex-1 overflow-y-auto p-2">
          {!query.trim() && results.length > 0 && (
            <p className="px-2.5 pt-1 pb-2 text-[11.5px] font-medium text-muted">Recent</p>
          )}
          {items.length === 0 ? (
            <p className="px-2.5 py-8 text-center text-[13px] text-muted">
              {query.trim()
                ? 'No study sessions, mock interviews or chats match.'
                : 'Your study sessions, mock interviews and chats will show up here.'}
            </p>
          ) : (
            results.map((r) => {
              const sessionIndex = ++n
              return (
                <section key={r.lesson.id} aria-label={r.lesson.title} className="mb-1.5">
                  <Row
                    index={sessionIndex}
                    active={active === sessionIndex}
                    onHover={() => setActive(sessionIndex)}
                    onClick={items[sessionIndex].open}
                  >
                    <BookOpen className="size-4 shrink-0 text-icon-muted" strokeWidth={1.75} />
                    <span className="min-w-0 flex-1 truncate text-[13.5px] font-medium text-ink-strong">
                      {r.lesson.title}
                    </span>
                    <span className="shrink-0 text-[11.5px] text-muted">{r.chapter}</span>
                  </Row>
                  {r.conversations.map((h) => {
                    const i = ++n
                    return (
                      <Row
                        key={h.conversation.id}
                        index={i}
                        active={active === i}
                        onHover={() => setActive(i)}
                        onClick={items[i].open}
                        className="pl-9"
                      >
                        <MessageSquare
                          className="mt-0.5 size-3.5 shrink-0 self-start text-icon-muted"
                          strokeWidth={1.75}
                        />
                        <span className="min-w-0 flex-1">
                          <span className="block text-[11.5px] text-muted">
                            {label(h.conversation)}
                          </span>
                          <span className="mt-0.5 line-clamp-2 block text-[13px] text-ink">
                            {h.snippet[0]}
                            {h.snippet[1] && (
                              <mark className="rounded-sm bg-level-medium/25 px-0.5 text-ink-strong">
                                {h.snippet[1]}
                              </mark>
                            )}
                            {h.snippet[2]}
                          </span>
                        </span>
                      </Row>
                    )
                  })}
                </section>
              )
            })
          )}
          {mocks.length > 0 && (
            <section aria-label="Mock interviews" className="mb-1.5">
              <p className="px-2.5 pt-2 pb-1 text-[11.5px] font-medium text-muted">
                Mock interviews
              </p>
              {mocks.map((h) => {
                const i = ++n
                return (
                  <Row
                    key={h.mock.id}
                    index={i}
                    active={active === i}
                    onHover={() => setActive(i)}
                    onClick={items[i].open}
                  >
                    <MessagesSquare
                      className="mt-0.5 size-4 shrink-0 self-start text-icon-muted"
                      strokeWidth={1.75}
                    />
                    <span className="min-w-0 flex-1">
                      <span className="block text-[13.5px] font-medium text-ink-strong">
                        {mockTitle(h.mock)}
                      </span>
                      <span className="block text-[11.5px] text-muted">
                        {when(h.mock.updatedAt)} · {h.mock.role}
                      </span>
                      {h.snippet[2] || h.snippet[1] ? (
                        <span className="mt-0.5 line-clamp-2 block text-[13px] text-ink">
                          {h.snippet[0]}
                          {h.snippet[1] && (
                            <mark className="rounded-sm bg-level-medium/25 px-0.5 text-ink-strong">
                              {h.snippet[1]}
                            </mark>
                          )}
                          {h.snippet[2]}
                        </span>
                      ) : null}
                    </span>
                  </Row>
                )
              })}
            </section>
          )}
          {chats.length > 0 && (
            <section aria-label="Chats" className="mb-1.5">
              <p className="px-2.5 pt-2 pb-1 text-[11.5px] font-medium text-muted">Chats</p>
              {chats.map((c) => {
                const i = ++n
                return (
                  <Row
                    key={c.id}
                    index={i}
                    active={active === i}
                    onHover={() => setActive(i)}
                    onClick={items[i].open}
                  >
                    <MessageSquareText
                      className="size-4 shrink-0 text-icon-muted"
                      strokeWidth={1.75}
                    />
                    <span className="min-w-0 flex-1 truncate text-[13.5px] font-medium text-ink-strong">
                      {c.title}
                    </span>
                    <span className="shrink-0 text-[11.5px] text-muted">{when(c.at)}</span>
                  </Row>
                )
              })}
            </section>
          )}
        </div>
      </div>
    </Modal>
  )
}

function Row({
  index,
  active,
  onHover,
  onClick,
  className,
  children,
}: {
  index: number
  active: boolean
  onHover: () => void
  onClick: () => void
  className?: string
  children: React.ReactNode
}) {
  return (
    <button
      type="button"
      data-item={index}
      onMouseMove={onHover}
      onClick={onClick}
      className={cn(
        'flex w-full items-center gap-2.5 rounded-lg px-2.5 py-2 text-left',
        active && 'bg-row',
        className,
      )}
    >
      {children}
    </button>
  )
}

const when = (at: number) =>
  new Date(at).toLocaleString(undefined, {
    month: 'short',
    day: 'numeric',
    hour: 'numeric',
    minute: '2-digit',
  })
const label = (c: Conversation) => `${when(c.updatedAt)} · ${originLabel(c)}`
