import { X } from 'lucide-react'
import { useRef, useState } from 'react'
import { CHAPTERS } from '@/data/curriculum'
import { matchesSearch, TOPIC_QUESTIONS, type Question } from '@/data/questions'
import { normalize } from '@/lib/utils'
import { ListSearch } from '../shared/ListSearch'
import { Modal } from '../shared/Modal'

const ALL = CHAPTERS.flatMap((c) => TOPIC_QUESTIONS[c])
const SHOWN = 50

// Pick a question from the bank: a study session's questions first, or a search of the whole bank
// (the Question Bank's own search). Only the wording shows here; the answer stays hidden. Study
// attaches it to the next turn; a drill moves on to it. `onClose` gets the question picked, after
// the dialog's exit.
export default function QuestionPicker({
  lessonId,
  title = 'Attach a question',
  note = 'Your tutor sees it with your next message. Its answer stays hidden until you show it.',
  onClose,
}: {
  lessonId: string
  title?: string
  note?: string
  onClose: (picked?: Question) => void
}) {
  const [query, setQuery] = useState('')
  const picked = useRef<Question>(undefined)
  const q = normalize(query.trim())
  const found = q
    ? ALL.filter((x) => matchesSearch(x, q))
    : ALL.filter((x) => x.lesson === lessonId || x.lessons?.includes(lessonId))
  return (
    <Modal
      label={title}
      className="items-center justify-center p-4 max-[700px]:p-0"
      onClose={() => onClose(picked.current)}
    >
      <div className="flex max-h-[min(640px,100%)] w-full max-w-[560px] flex-col overflow-hidden rounded-xl border border-card-border bg-surface shadow-lg max-[700px]:h-full max-[700px]:max-h-none max-[700px]:rounded-none max-[700px]:border-0">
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
        <div className="px-6 pb-3 max-[700px]:px-4 [&>label]:w-full">
          <ListSearch value={query} onChange={setQuery} label="Search the Question Bank" />
        </div>
        <p
          className="border-b border-card-border px-6 pb-2 text-[12px] text-card-body max-[700px]:px-4"
          role="status"
        >
          {q
            ? `${found.length} ${found.length === 1 ? 'match' : 'matches'}${found.length > SHOWN ? `, the first ${SHOWN} shown` : ''}`
            : found.length
              ? `${found.length} ${found.length === 1 ? 'question' : 'questions'} in this study session`
              : 'Search to find a question'}
        </p>
        <ul className="min-h-0 flex-1 overflow-y-auto px-3 py-2 max-[700px]:px-1">
          {found.slice(0, SHOWN).map((x) => (
            <li key={x.id}>
              <button
                type="button"
                data-close
                onClick={() => (picked.current = x)}
                className="flex min-h-11 w-full items-baseline gap-3 rounded-lg px-3 py-2.5 text-left text-[13.5px] leading-[1.45] text-ink hover:bg-row"
              >
                <span className="w-16 shrink-0 text-[12px] font-medium whitespace-nowrap text-card-body tabular-nums">
                  {x.number}
                </span>{' '}
                <span className="min-w-0">{x.q}</span>
              </button>
            </li>
          ))}
          {q && found.length === 0 && (
            <li className="px-3 py-6 text-center text-[13px] text-card-body">
              No questions match “{query.trim()}”.
            </li>
          )}
        </ul>
      </div>
    </Modal>
  )
}
