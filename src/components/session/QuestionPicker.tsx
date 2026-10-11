import { ChevronDown, X } from 'lucide-react'
import { useEffectEvent, useId, useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import { CHAPTER_SHORT, CHAPTERS, type Chapter } from '@/data/curriculum'
import {
  chapterOf,
  DIFFICULTIES,
  matchesSearch,
  TOPIC_QUESTIONS,
  type Difficulty,
  type Question,
} from '@/data/questions'
import { exit, useIndicator } from '@/lib/motion'
import { normalize, rovingTabs } from '@/lib/utils'
import { KeyPointList } from '../questions/KeyPoints'
import { QuestionMeta } from '../questions/MetaIcons'
import { ListSearch } from '../shared/ListSearch'
import { Modal } from '../shared/Modal'

const ALL = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const SHOWN = 50

type PickerProps = {
  lessonId?: string
  title?: string
  note?: string
  onClose: (picked?: Question) => void
}

// Pick a question from the bank in a dialog (study, drills). `onClose` gets the question picked,
// after the dialog's exit.
export default function QuestionPicker({ title = 'Attach a question', ...props }: PickerProps) {
  const picked = useRef<Question>(undefined)
  return (
    <Modal
      label={title}
      className="items-center justify-center p-4 max-[700px]:p-0"
      onClose={() => props.onClose(picked.current)}
    >
      <div className="flex max-h-[min(640px,100%)] w-full max-w-[560px] flex-col overflow-hidden rounded-xl border border-card-border bg-surface shadow-lg max-[700px]:h-full max-[700px]:max-h-none max-[700px]:rounded-none max-[700px]:border-0">
        <Chooser {...props} title={title} onPick={(x) => (picked.current = x)} />
      </div>
    </Modal>
  )
}

// The AI Coach's picker: a panel that rises from the composer like its + menu, as wide as it and
// no taller than the room above it, leaving the page in view. It goes in AIComposer's `popover`
// slot. Escape, × or a click outside closes it; focus goes back to the + button unless that click
// moved it elsewhere. `onClose` gets the question picked, after the panel's exit.
export function QuestionPopover({ title = 'Attach question', ...props }: PickerProps) {
  const picked = useRef<Question>(undefined)
  const ref = useRef<HTMLDivElement>(null)
  const close = () => exit(ref.current, () => props.onClose(picked.current))
  const outside = useEffectEvent((event: MouseEvent) => {
    if (!ref.current?.contains(event.target as Node)) close()
  })
  useLayoutEffect(() => {
    const panel = ref.current!
    const composer = panel.parentElement!
    const previous = document.activeElement as HTMLElement | null
    // The room above the composer caps the panel's height (AIComposer.css); on a short screen
    // scrolled past it, the composer first comes into view.
    composer.scrollIntoView?.({ block: 'nearest' })
    const fit = () =>
      panel.style.setProperty('--space-above', `${composer.getBoundingClientRect().top}px`)
    fit()
    panel.querySelector('input')?.focus()
    // A click, so focus has already moved to whatever was clicked; listened for once the click
    // that opened it is over.
    const listen = setTimeout(() => document.addEventListener('click', outside))
    window.addEventListener('resize', fit)
    window.addEventListener('scroll', fit, true)
    return () => {
      clearTimeout(listen)
      document.removeEventListener('click', outside)
      window.removeEventListener('resize', fit)
      window.removeEventListener('scroll', fit, true)
      const now = document.activeElement
      if ((now === document.body || panel.contains(now)) && previous?.isConnected)
        previous.focus({ preventScroll: true })
    }
  }, [])
  return (
    <div
      ref={ref}
      role="dialog"
      aria-modal="false"
      aria-label={title}
      className="wsp-popover wsp-composer-popover"
      onKeyDown={(event) => {
        if (event.key !== 'Escape') return
        event.stopPropagation()
        close()
      }}
      onClick={(event) => {
        if ((event.target as Element).closest('[data-close]')) close()
      }}
    >
      <Chooser {...props} title={title} onPick={(x) => (picked.current = x)} />
    </div>
  )
}

// A study session's questions first (or, without one, the whole bank), narrowed by the Question
// Bank's own search and a topic and difficulty. Only the wording shows; the answer stays hidden.
// Study attaches the pick to the next turn; a drill moves on to it; the AI Coach opens a chat
// about it. The × and each row are marked `data-close` for the dialog or panel to close on.
function Chooser({
  lessonId,
  title,
  note = 'Your tutor sees it with your next message. Its answer stays hidden until you show it.',
  onPick,
}: Omit<PickerProps, 'onClose'> & { title: string; onPick: (x: Question) => void }) {
  const [query, setQuery] = useState('')
  const [topic, setTopic] = useState<Chapter | ''>('')
  const [difficulty, setDifficulty] = useState<Difficulty | ''>('')
  const q = normalize(query.trim())
  const narrowed = Boolean(q || topic || difficulty)
  const found =
    narrowed || !lessonId
      ? (topic ? TOPIC_QUESTIONS[topic] : ALL).filter(
          (x) => (!difficulty || x.difficulty === difficulty) && matchesSearch(x, q),
        )
      : ALL.filter((x) => x.lesson === lessonId || x.lessons?.includes(lessonId))
  const first = found.length > SHOWN ? `, the first ${SHOWN} shown` : ''
  return (
    <>
      <div className="flex items-start gap-4 px-6 pt-5 pb-3 max-[700px]:px-4">
        <div className="min-w-0 flex-1">
          <h2 className="text-[18px] leading-6 font-semibold tracking-[-0.015em] text-ink-strong">
            {title}
          </h2>
          <p className="mt-1 text-[12.5px] text-card-body">{note}</p>
        </div>
        <button
          type="button"
          aria-label="Close"
          data-close
          className="-mt-2 -mr-2 flex size-11 shrink-0 items-center justify-center rounded-md text-icon-muted transition-colors hover:bg-row hover:text-ink-strong"
        >
          <X className="size-4" strokeWidth={2} aria-hidden="true" />
        </button>
      </div>
      <div className="flex flex-wrap gap-2 px-6 pb-3 max-[700px]:px-4 [&>label]:w-full">
        <ListSearch value={query} onChange={setQuery} label="Search questions" />
        <Select label="Topic" value={topic} onChange={(v) => setTopic(v as Chapter | '')}>
          <option value="">All topics</option>
          {CHAPTERS.map((c) => (
            <option key={c} value={c}>
              {c}
            </option>
          ))}
        </Select>
        <Select
          label="Difficulty"
          value={difficulty}
          onChange={(v) => setDifficulty(v as Difficulty | '')}
        >
          <option value="">All difficulties</option>
          {DIFFICULTIES.map((d) => (
            <option key={d.id} value={d.id}>
              {d.label}
            </option>
          ))}
        </Select>
      </div>
      <p
        className="border-b border-card-border px-6 pb-2 text-[12px] text-card-body max-[700px]:px-4"
        role="status"
      >
        {narrowed
          ? `${found.length} ${found.length === 1 ? 'match' : 'matches'}${first}`
          : !lessonId
            ? `${found.length} questions${first}`
            : found.length
              ? `${found.length} ${found.length === 1 ? 'question' : 'questions'} in this study session`
              : 'Search to find a question'}
      </p>
      {/* Rows fade out at the bottom edge rather than being cut off there */}
      <ul className="min-h-0 flex-1 overflow-y-auto mask-b-from-[calc(100%-24px)] px-3 pt-2 pb-6 max-[700px]:px-1">
        {found.slice(0, SHOWN).map((x) => (
          <li key={x.id}>
            <button
              type="button"
              data-close
              onClick={() => onPick(x)}
              className="flex min-h-11 w-full flex-col gap-1 rounded-lg px-3 py-2.5 text-left hover:bg-row"
            >
              <span className="flex flex-wrap items-center gap-x-3 gap-y-1 text-[13px] text-muted">
                <span className="font-medium whitespace-nowrap tabular-nums">{x.number}</span>{' '}
                <span>{CHAPTER_SHORT[chapterOf(x)]}</span> <QuestionMeta question={x} hideWays />
              </span>{' '}
              <span className="text-[14px] leading-[1.45] text-ink-strong">{x.q}</span>
            </button>
          </li>
        ))}
        {narrowed && found.length === 0 && (
          <li className="px-3 py-6 text-center text-[13px] text-card-body">
            {q ? `No questions match “${query.trim()}”.` : 'No questions match these filters.'}
          </li>
        )}
      </ul>
    </>
  )
}

// A picked question in the composer, as the Coach's own composer shows one: its number and topic,
// its wording, a chevron that opens the answer under it (Full answer | Key points), and remove.
// It pops in when attached. Here with the picker, so the bank loads only once a question is.
export function AttachedQuestion({
  question,
  open,
  onToggle,
  onRemove,
}: {
  question: Question
  open: boolean
  onToggle: () => void
  onRemove: () => void
}) {
  const id = useId()
  const points = question.keyPoints ?? []
  const [view, setView] = useState<'full' | 'points'>('full')
  const pill = useIndicator<HTMLDivElement>(`${open}:${view}`)
  const tabs: { id: typeof view; label: string }[] = [
    { id: 'full', label: 'Full answer' },
    ...(points.length > 0 ? [{ id: 'points' as const, label: 'Key points' }] : []),
  ]
  return (
    <div
      className="wsp-attached enter-pop"
      role="group"
      aria-label={`Attached ${question.number}`}
      data-open={open || undefined}
    >
      <div className="wsp-attached-head">
        <div className="min-w-0 flex-1">
          <p className="wsp-attached-meta">
            {question.number} · {CHAPTER_SHORT[chapterOf(question)]}
          </p>
          <p className="wsp-attached-prompt">{question.q}</p>
        </div>
        <button
          type="button"
          aria-label={open ? 'Hide answer' : 'Show answer'}
          title={open ? 'Hide answer' : 'Show answer'}
          aria-expanded={open}
          aria-controls={id}
          onClick={onToggle}
        >
          <ChevronDown className="wsp-attached-chevron size-4" strokeWidth={2} aria-hidden="true" />
        </button>
        <button
          type="button"
          aria-label={`Remove ${question.number}`}
          title={`Remove ${question.number}`}
          onClick={onRemove}
        >
          <X className="size-4" strokeWidth={2} aria-hidden="true" />
        </button>
      </div>
      <div id={id} className="wsp-attached-answer" hidden={!open}>
        {tabs.length > 1 && (
          <div
            ref={pill}
            role="tablist"
            aria-label="Answer view"
            className="coach-switch slide-indicator"
            onBlur={rovingTabs.onBlur}
            onKeyDown={rovingTabs.onKeyDown}
          >
            {tabs.map((tab) => (
              <button
                key={tab.id}
                type="button"
                role="tab"
                id={`${id}-${tab.id}`}
                aria-selected={tab.id === view}
                aria-controls={`${id}-panel`}
                tabIndex={tab.id === view ? 0 : -1}
                onClick={() => setView(tab.id)}
              >
                {tab.label}
              </button>
            ))}
          </div>
        )}
        {/* The answer fades out at the bottom edge rather than being cut off there */}
        <div
          id={`${id}-panel`}
          role={tabs.length > 1 ? 'tabpanel' : undefined}
          aria-labelledby={tabs.length > 1 ? `${id}-${view}` : undefined}
          className="wsp-attached-body mask-b-from-[calc(100%-20px)]"
        >
          {view === 'points' ? (
            <KeyPointList points={points} />
          ) : (
            <p className="whitespace-pre-line">{question.a}</p>
          )}
        </div>
      </div>
    </div>
  )
}

// A filter under the search, styled like the role picker's select.
function Select({
  label,
  value,
  onChange,
  children,
}: {
  label: string
  value: string
  onChange: (value: string) => void
  children: ReactNode
}) {
  return (
    <span className="relative min-w-0 flex-1 basis-28">
      <select
        aria-label={label}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        className="min-h-11 w-full cursor-pointer appearance-none truncate rounded-lg border border-control-border bg-surface py-2 pr-9 pl-3 text-[13px] leading-5 text-ink-strong hover:bg-row"
      >
        {children}
      </select>
      <ChevronDown
        className="pointer-events-none absolute top-1/2 right-2.5 size-4 -translate-y-1/2 text-icon-muted"
        strokeWidth={1.75}
        aria-hidden="true"
      />
    </span>
  )
}
