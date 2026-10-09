import { Check, CornerDownLeft, Pencil } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { cn } from '@/lib/utils'

// The coordinator's open question, docked above the composer: numbered options (or checkboxes, to
// pick several), then "Something else" to answer in their own words, with Skip (take the default)
// or Done. Keyboard: ↑/↓ move, Enter picks, 1–9 pick directly. It rises in as each question opens;
// while the coordinator replies (`busy`) it stays in place, dimmed and out of reach.

export type CardOption = {
  id: string
  label: string
  detail?: string
  // Shown after the label, e.g. "(recommended)".
  tag?: string
  // Why it can't be picked, when it can't.
  disabled?: string
}

export function QuestionCard({
  title,
  active = true,
  busy = false,
  options,
  multi,
  onPick,
  onOther,
  onSkip,
}: {
  title: string
  active?: boolean
  busy?: boolean
  options: CardOption[]
  // Pick several, then Done.
  multi?: { selected: string[]; onToggle: (id: string) => void; onDone: () => void }
  onPick: (option: CardOption) => void
  onOther: (text: string) => void
  onSkip?: () => void
}) {
  const first = Math.max(
    0,
    options.findIndex((o) => !o.disabled),
  )
  const [focus, setFocus] = useState(first)
  const [writing, setWriting] = useState(false)
  const [other, setOther] = useState('')
  const rows = useRef<(HTMLButtonElement | null)[]>([])

  const choose = (i: number) => {
    const o = options[i]
    if (!o || o.disabled) return
    if (multi) multi.onToggle(o.id)
    else onPick(o)
  }

  // Keys work anywhere except while typing.
  useEffect(() => {
    if (!active || busy) return
    const onKey = (e: KeyboardEvent) => {
      const el = e.target as HTMLElement | null
      if (el?.closest('input, textarea, [contenteditable="true"]')) return
      if (e.metaKey || e.ctrlKey || e.altKey) return
      const step = (d: number) => {
        e.preventDefault()
        setFocus((f) => {
          let i = f
          for (let n = 0; n < options.length; n++) {
            i = (i + d + options.length) % options.length
            if (!options[i].disabled) break
          }
          rows.current[i]?.focus()
          return i
        })
      }
      if (e.key === 'ArrowDown') step(1)
      else if (e.key === 'ArrowUp') step(-1)
      else if (e.key === 'Enter' && !el?.closest('button')) {
        e.preventDefault()
        choose(focus)
      } else if (/^[1-9]$/.test(e.key) && Number(e.key) <= options.length) {
        e.preventDefault()
        choose(Number(e.key) - 1)
      }
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  })

  const send = () => {
    const text = other.trim()
    if (!text) return
    setOther('')
    setWriting(false)
    onOther(text)
  }

  return (
    <div
      role="dialog"
      aria-label={title}
      aria-busy={busy || undefined}
      inert={busy}
      className={cn(
        'enter-rise mb-2 rounded-xl border border-card-border-hover bg-surface p-2 transition-opacity',
        busy && 'opacity-50',
      )}
    >
      <p className="px-2 pt-1.5 pb-2 text-[14.5px] leading-snug text-ink-strong">{title}</p>
      <div className="divide-y divide-card-border">
        {options.map((o, i) => {
          const on = multi?.selected.includes(o.id)
          const focused = focus === i
          return (
            <button
              key={o.id}
              ref={(el) => {
                rows.current[i] = el
              }}
              type="button"
              disabled={!!o.disabled}
              title={o.disabled}
              aria-pressed={multi ? on : undefined}
              onClick={() => {
                setFocus(i)
                choose(i)
              }}
              onMouseEnter={() => !o.disabled && setFocus(i)}
              className={cn(
                'flex w-full items-center gap-3 rounded-lg px-2 py-2 text-left transition-colors disabled:cursor-not-allowed disabled:opacity-45',
                focused && !o.disabled
                  ? 'bg-row ring-1 ring-search-border-focus ring-inset'
                  : 'hover:bg-row',
              )}
            >
              <span
                aria-hidden="true"
                className={cn(
                  'flex size-7 shrink-0 items-center justify-center rounded-md text-[12.5px] tabular-nums',
                  multi && on
                    ? 'bg-ink-strong text-on-ink'
                    : focused
                      ? 'bg-card-border text-ink-strong'
                      : 'bg-row text-muted',
                )}
              >
                {multi ? on ? <Check className="size-3.5" strokeWidth={3} /> : null : i + 1}
              </span>
              <span className="min-w-0 flex-1">
                <span className="block text-[14px] text-ink-strong">
                  {o.label}
                  {o.tag && <span className="ml-1.5 text-muted">{o.tag}</span>}
                </span>
                {(o.disabled || o.detail) && (
                  <span className="block text-[12.5px] leading-snug text-card-body">
                    {o.disabled ?? o.detail}
                  </span>
                )}
              </span>
              {focused && !o.disabled && !multi && (
                <CornerDownLeft className="size-3.5 shrink-0 text-icon-muted" strokeWidth={2} />
              )}
            </button>
          )
        })}
        <div className="flex items-center gap-3 px-2 py-2">
          <span
            aria-hidden="true"
            className="flex size-7 shrink-0 items-center justify-center rounded-md bg-row text-muted"
          >
            <Pencil className="size-3.5" strokeWidth={1.75} />
          </span>
          {writing ? (
            <input
              aria-label="Something else"
              autoFocus
              value={other}
              onChange={(e) => setOther(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault()
                  send()
                } else if (e.key === 'Escape') {
                  setWriting(false)
                  setOther('')
                }
              }}
              placeholder="Say what you want instead"
              className="h-10 min-w-0 flex-1 bg-transparent text-[14px] text-ink outline-none placeholder:text-placeholder"
            />
          ) : (
            <button
              type="button"
              onClick={() => setWriting(true)}
              className="h-10 min-w-0 flex-1 text-left text-[14px] text-muted hover:text-ink-strong"
            >
              Something else
            </button>
          )}
          {writing ? (
            <Action onClick={send} disabled={!other.trim()}>
              Send
            </Action>
          ) : multi ? (
            <Action onClick={multi.onDone} disabled={!multi.selected.length} primary>
              Done
            </Action>
          ) : (
            onSkip && <Action onClick={onSkip}>Skip</Action>
          )}
        </div>
      </div>
    </div>
  )
}

function Action({
  onClick,
  disabled,
  primary,
  children,
}: {
  onClick: () => void
  disabled?: boolean
  primary?: boolean
  children: React.ReactNode
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className={cn(
        'h-10 shrink-0 rounded-lg px-4 text-[13px] transition-colors disabled:border-card-border disabled:bg-tab disabled:text-muted',
        primary
          ? 'bg-brand font-medium text-page hover:brightness-95'
          : 'border border-card-border-hover text-ink hover:bg-row',
      )}
    >
      {children}
    </button>
  )
}
