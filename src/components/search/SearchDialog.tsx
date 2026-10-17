import { BookOpen, MessageSquareText, Search, UsersRound, X } from 'lucide-react'
import { useEffect, useId, useState, type ReactNode } from 'react'
import { useCoachChats } from '@/data/coachChats'
import {
  chapterOf,
  mockHistory,
  searchChats,
  searchHistory,
  searchMocks,
  studyHistory,
} from '@/data/historySearch'
import { mockTitle, useProgress } from '@/data/progress'
import { cn } from '@/lib/utils'
import { Modal } from '@/components/shared/Modal'

// Search across the student's history (⌘K or the sidebar's Search), as a command palette. With
// nothing typed it lists the 8 most recent study sessions, mock interviews and chats. A query finds
// study sessions by title and their saved conversations by what was said, mock interviews by their
// transcripts and Coach chats by title, grouped by kind. Arrow keys, Home and End move, Enter
// opens, Escape closes. A conversation or transcript match opens at the matching message.

type Kind = 'study' | 'mock' | 'chat'
type Row = {
  key: string
  kind: Kind
  title: string
  meta?: string
  at?: number
  // The text around a match inside a message, when that is what matched.
  snippet?: string
  open: () => void
}

const ICON = { study: BookOpen, mock: UsersRound, chat: MessageSquareText }
const GROUPS: [Kind, string][] = [
  ['study', 'Study sessions'],
  ['mock', 'Mock interviews'],
  ['chat', 'Chats'],
]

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
  const chats = useCoachChats()
  const [query, setQuery] = useState('')
  const [active, setActive] = useState(0)
  const id = useId()
  const q = query.trim()
  const words = q.toLowerCase().split(/\s+/)

  const studied = studyHistory(progress)
  const lastStudied = new Map(studied.map((s) => [s.id, s.at]))
  const chatRow = (c: { id: string; title: string; at: number }): Row => ({
    key: c.id,
    kind: 'chat',
    title: c.title,
    at: c.at,
    open: () => onOpenChat(c.id),
  })

  const groups: [label: string, rows: Row[]][] = q
    ? (() => {
        const found: Record<Kind, Row[]> = {
          study: searchHistory(q, progress.conversations).flatMap((r): Row[] =>
            r.conversations.length
              ? r.conversations.map((h) => ({
                  key: h.conversation.id,
                  kind: 'study',
                  title: r.lesson.title,
                  meta: r.chapter,
                  at: h.conversation.updatedAt,
                  snippet: snippet(h.snippet),
                  open: () => onOpenConversation(r.lesson.id, h.conversation.id, h.at),
                }))
              : [
                  {
                    key: r.lesson.id,
                    kind: 'study',
                    title: r.lesson.title,
                    meta: r.chapter,
                    at: lastStudied.get(r.lesson.id),
                    open: () => onOpenSession(r.lesson.id),
                  },
                ],
          ),
          // By name ("Coffee chat"), then by what was said.
          mock: [
            ...Object.values(progress.mocks)
              .filter((m) => words.every((w) => mockTitle(m).toLowerCase().includes(w)))
              .sort((a, b) => b.updatedAt - a.updatedAt)
              .map((m) => ({ mock: m, snippet: undefined })),
            ...searchMocks(q, progress.mocks).map((h) => ({
              mock: h.mock,
              snippet: snippet(h.snippet),
            })),
          ]
            .filter((h, i, all) => all.findIndex((x) => x.mock.id === h.mock.id) === i)
            .map((h) => ({
              key: h.mock.id,
              kind: 'mock',
              title: mockTitle(h.mock),
              meta: h.mock.role,
              at: h.mock.updatedAt,
              snippet: h.snippet,
              open: () => onOpenMock(h.mock.id),
            })),
          chat: searchChats(q, chats).map(chatRow),
        }
        return GROUPS.map(([kind, label]) => [label, found[kind]] as [string, Row[]]).filter(
          ([, rows]) => rows.length,
        )
      })()
    : [
        [
          'Recent',
          [
            ...studied.map((s): Row => ({
              key: s.id,
              kind: 'study',
              title: s.title,
              meta: chapterOf(s.id),
              at: s.at,
              open: () => onOpenSession(s.id),
            })),
            ...mockHistory(progress).map((m): Row => ({
              key: m.id,
              kind: 'mock',
              title: m.title,
              meta: progress.mocks[m.id]?.role,
              at: m.at,
              open: () => onOpenMock(m.id),
            })),
            ...chats.map(chatRow),
          ]
            .sort((a, b) => (b.at ?? 0) - (a.at ?? 0))
            .slice(0, 8),
        ] as [string, Row[]],
      ].filter(([, rows]) => rows.length)

  const rows = groups.flatMap(([, rows]) => rows)
  const current = Math.min(active, rows.length - 1)
  const optionId = (i: number) => `${id}-option-${i}`

  useEffect(() => {
    if (current >= 0)
      document.getElementById(optionId(current))?.scrollIntoView?.({ block: 'nearest' })
  })

  let n = -1
  return (
    <Modal
      label="Search your study history"
      className="search-dialog items-start justify-center px-4 pt-[15vh] max-sm:pt-4"
      onClose={onClose}
    >
      <div className="flex max-h-[min(560px,70vh)] w-full max-w-[640px] flex-col overflow-hidden rounded-xl border border-card-border bg-surface shadow-[0_24px_48px_-16px_rgb(15_19_24/0.28),0_2px_6px_rgb(15_19_24/0.06)]">
        <div className="flex h-[52px] shrink-0 items-center gap-3 border-b border-card-border pr-2 pl-4">
          <Search
            className="size-[18px] shrink-0 text-search-icon"
            strokeWidth={2}
            aria-hidden="true"
          />
          <input
            role="combobox"
            aria-label="Search"
            aria-expanded={rows.length > 0}
            aria-controls={`${id}-list`}
            aria-autocomplete="list"
            aria-activedescendant={current >= 0 ? optionId(current) : undefined}
            autoComplete="off"
            spellCheck={false}
            value={query}
            onChange={(e) => {
              setQuery(e.target.value)
              setActive(0)
            }}
            onKeyDown={(e) => {
              const last = rows.length - 1
              const to = {
                ArrowDown: current < last ? current + 1 : 0,
                ArrowUp: current > 0 ? current - 1 : last,
                Home: 0,
                End: last,
              }[e.key]
              if (to !== undefined && last >= 0) {
                e.preventDefault()
                setActive(to)
              } else if (e.key === 'Enter') rows[current]?.open()
            }}
            placeholder="Search your history"
            className="search-input h-full min-w-0 flex-1 bg-transparent text-[16px] text-ink-strong placeholder:text-search-placeholder"
          />
          <Kbd className="mr-2 max-sm:hidden pointer-coarse:hidden">esc</Kbd>
          <button
            type="button"
            aria-label="Close search"
            data-close
            className="hidden size-11 shrink-0 items-center justify-center rounded-lg text-muted hover:bg-row hover:text-ink max-sm:flex pointer-coarse:flex"
          >
            <X size={18} aria-hidden="true" />
          </button>
        </div>

        <p className="sr-only" aria-live="polite">
          {q ? `${rows.length} ${rows.length === 1 ? 'result' : 'results'}` : ''}
        </p>
        {rows.length === 0 ? (
          <div className="px-6 py-10 text-center">
            <p className="text-[14px] font-medium text-ink-strong">
              {q ? `No matches for “${q}”` : 'Nothing to search yet'}
            </p>
            <p className="mt-1 text-[13px] text-muted">
              {q
                ? 'Try a topic, a session title or a word from one of your answers.'
                : 'Your study sessions, mock interviews and chats will show up here.'}
            </p>
          </div>
        ) : (
          <div
            id={`${id}-list`}
            role="listbox"
            aria-label="Results"
            className="min-h-0 overflow-y-auto overscroll-contain p-2"
          >
            {groups.map(([label, group]) => (
              <div
                key={label}
                role="group"
                aria-labelledby={`${id}-${label}`}
                className="not-first:mt-2"
              >
                <div
                  id={`${id}-${label}`}
                  className="flex items-baseline gap-1.5 px-2.5 pt-1.5 pb-1 text-[12px] font-medium text-muted"
                >
                  {label}
                  {q && (
                    <span className="font-normal text-muted-faint tabular-nums">
                      {group.length}
                    </span>
                  )}
                </div>
                {group.map((row) => {
                  const i = ++n
                  const Icon = ICON[row.kind]
                  return (
                    <div
                      key={row.kind + row.key}
                      id={optionId(i)}
                      role="option"
                      aria-selected={i === current}
                      onMouseMove={() => i !== current && setActive(i)}
                      onClick={row.open}
                      className={cn(
                        'flex min-h-11 cursor-pointer items-center gap-3 rounded-lg px-2.5 py-2',
                        i === current && 'bg-tab',
                      )}
                    >
                      <Icon
                        className="size-4 shrink-0 text-icon-muted"
                        strokeWidth={1.75}
                        aria-hidden="true"
                      />
                      <div className="min-w-0 flex-1">
                        <div className="flex items-baseline gap-3">
                          <span className="min-w-0 flex-1 truncate text-[14px] text-ink-strong">
                            <Marked text={row.title} query={q} />
                          </span>
                          {/* The date always shows; on phones the topic gives the title its room */}
                          {row.meta && (
                            <span className="max-w-[40%] shrink-0 truncate text-[12px] text-muted max-sm:hidden">
                              {row.meta}
                            </span>
                          )}
                          {row.at && (
                            <span className="shrink-0 text-[12px] whitespace-nowrap text-muted">
                              {shortDate(row.at)}
                            </span>
                          )}
                        </div>
                        {row.snippet && (
                          <p className="mt-0.5 truncate text-[12.5px] text-muted">
                            <Marked text={row.snippet} query={q} />
                          </p>
                        )}
                      </div>
                    </div>
                  )
                })}
              </div>
            ))}
          </div>
        )}

        <div className="flex h-9 shrink-0 items-center gap-4 border-t border-card-border px-4 text-[12px] text-muted max-sm:hidden pointer-coarse:hidden">
          <span className="flex items-center gap-1.5">
            <span className="flex gap-0.5">
              <Kbd>↑</Kbd>
              <Kbd>↓</Kbd>
            </span>
            navigate
          </span>
          <span className="flex items-center gap-1.5">
            <Kbd>↵</Kbd>
            open
          </span>
          <span className="flex items-center gap-1.5">
            <Kbd>esc</Kbd>
            close
          </span>
        </div>
      </div>
    </Modal>
  )
}

const Kbd = ({ children, className }: { children: ReactNode; className?: string }) => (
  <kbd
    className={cn(
      'inline-flex h-5 min-w-5 items-center justify-center rounded-[5px] border border-card-border bg-page px-1 font-sans text-[11px] leading-none font-medium text-muted',
      className,
    )}
  >
    {children}
  </kbd>
)

// `text` with every word of the query highlighted.
function Marked({ text, query }: { text: string; query: string }) {
  const words = query.split(/\s+/).filter(Boolean)
  if (!words.length) return text
  const pattern = words
    .sort((a, b) => b.length - a.length)
    .map((w) => w.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'))
    .join('|')
  return text.split(new RegExp(`(${pattern})`, 'gi')).map((part, i) =>
    i % 2 ? (
      <mark key={i} className="rounded-[3px] bg-brand-soft text-ink-strong">
        {part}
      </mark>
    ) : (
      part
    ),
  )
}

// A match's snippet, with only a few words before the match so it stays in view on a phone.
const snippet = ([before, match, after]: [string, string, string]) =>
  `${before.length > 24 ? `…${before.slice(-24).trimStart()}` : before}${match}${after}`

// "Today", "Yesterday", or a short date ("Oct 6"; with the year when it isn't this year's).
function shortDate(at: number) {
  const midnight = (t: number) => new Date(t).setHours(0, 0, 0, 0)
  const days = Math.round((midnight(Date.now()) - midnight(at)) / 86_400_000)
  if (days === 0) return 'Today'
  if (days === 1) return 'Yesterday'
  const date = new Date(at)
  return date.toLocaleDateString(undefined, {
    month: 'short',
    day: 'numeric',
    year: date.getFullYear() === new Date().getFullYear() ? undefined : 'numeric',
  })
}
