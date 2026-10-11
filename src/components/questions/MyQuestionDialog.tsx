import { X } from 'lucide-react'
import { useId, useState } from 'react'
import { Modal } from '@/components/shared/Modal'
import { brandButton, quietButton } from '@/components/shared/buttons'
import { CHAPTERS, type Chapter } from '@/data/curriculum'
import { LIMITS, saveMine, type MyQuestion } from '@/data/progress'
import { DIFFICULTIES, type Difficulty } from '@/data/questionMeta'
import { cn } from '@/lib/utils'

// Add question (or Edit question on one's card): the student's own question, over the page like
// Leave a note. The wording and an answer are needed; key points (one per line, up to five), the
// difficulty and a topic shape how it's drilled and where else it's listed.
export function MyQuestionDialog({
  question,
  onClose,
}: {
  question?: MyQuestion
  onClose: () => void
}) {
  const [q, setQ] = useState(question?.q ?? '')
  const [a, setA] = useState(question?.a ?? '')
  const [points, setPoints] = useState(question?.keyPoints.join('\n') ?? '')
  const [difficulty, setDifficulty] = useState<Difficulty>(question?.difficulty ?? 'medium')
  const [topic, setTopic] = useState<Chapter | ''>(question?.topic ?? '')
  const [errors, setErrors] = useState<Partial<Record<'q' | 'a' | 'points', string>>>({})
  const id = useId()
  const title = question ? `Edit ${question.number}` : 'Add a question'

  const save = () => {
    const keyPoints = points
      .split('\n')
      .map((p) => p.trim())
      .filter(Boolean)
    const found = {
      ...(!q.trim() && { q: 'Write the question.' }),
      ...(!a.trim() && { a: 'Write the answer you’d want to give.' }),
      ...(keyPoints.length > LIMITS.keyPoints
        ? { points: `Up to ${LIMITS.keyPoints} key points, one per line.` }
        : keyPoints.some((p) => p.length > LIMITS.point) && {
            points: `Keep each key point under ${LIMITS.point} characters.`,
          }),
    }
    setErrors(found)
    const first = Object.keys(found)[0]
    if (first) return document.getElementById(`${id}-${first}`)?.focus()
    saveMine({ id: question?.id, q, a, keyPoints, difficulty, ...(topic && { topic }) })
    onClose()
  }

  // Editing a field clears its error.
  const edit = (key: keyof typeof errors, set: (v: string) => void, value: string) => {
    set(value)
    setErrors(({ [key]: _gone, ...rest }) => rest)
  }

  const field =
    'mt-1.5 block w-full rounded-lg border bg-surface px-3 py-2.5 text-[14px] leading-normal text-ink placeholder:text-placeholder'
  const border = (bad?: string) => (bad ? 'border-weak' : 'border-control-border')
  const select =
    'mt-1.5 block min-h-11 w-full rounded-lg border border-control-border bg-surface px-2.5 text-[14px] text-ink'
  const label = 'block text-[13px] font-medium text-ink-strong'
  // An error under its field, read out with it.
  const error = (key: keyof typeof errors) =>
    errors[key] && (
      <p id={`${id}-${key}-error`} className="mt-1.5 text-[12.5px] text-weak">
        {errors[key]}
      </p>
    )
  const described = (key: keyof typeof errors, hint?: string) => ({
    'aria-invalid': !!errors[key],
    'aria-describedby':
      [hint, errors[key] && `${id}-${key}-error`].filter(Boolean).join(' ') || undefined,
  })

  return (
    <Modal label={title} onClose={onClose}>
      <form
        noValidate
        onSubmit={(e) => {
          e.preventDefault()
          save()
        }}
        className="m-auto max-h-[calc(100dvh-32px)] w-[min(560px,calc(100vw-32px))] overflow-y-auto rounded-xl border border-card-border bg-surface p-5 shadow-lg"
      >
        <div className="flex items-start gap-3">
          <h2 className="min-w-0 flex-1 pt-2.5 text-[16px] font-semibold text-ink-strong">
            {title}
          </h2>
          <button
            type="button"
            aria-label="Close"
            data-close
            className="-mt-1 -mr-2 flex size-11 shrink-0 items-center justify-center rounded-lg text-icon-muted hover:bg-row hover:text-ink-strong"
          >
            <X className="size-4" strokeWidth={2} />
          </button>
        </div>

        <div className="mt-3 space-y-4">
          <div>
            <label htmlFor={`${id}-q`} className={label}>
              Question
            </label>
            <textarea
              id={`${id}-q`}
              value={q}
              maxLength={LIMITS.prompt}
              rows={2}
              placeholder="As an interviewer would ask it"
              onChange={(e) => edit('q', setQ, e.target.value)}
              {...described('q')}
              className={cn('question-note min-h-[calc(2lh+22px)]!', field, border(errors.q))}
            />
            {error('q')}
          </div>
          <div>
            <label htmlFor={`${id}-a`} className={label}>
              Answer
            </label>
            <textarea
              id={`${id}-a`}
              value={a}
              maxLength={LIMITS.answer}
              rows={5}
              placeholder="The answer you’d give in the interview"
              onChange={(e) => edit('a', setA, e.target.value)}
              {...described('a')}
              className={cn('question-note', field, border(errors.a))}
            />
            {error('a')}
          </div>
          <div>
            <label htmlFor={`${id}-points`} className={label}>
              Key points <span className="font-normal text-muted">(optional)</span>
            </label>
            <textarea
              id={`${id}-points`}
              value={points}
              rows={3}
              placeholder="What the interviewer listens for, one per line"
              onChange={(e) => edit('points', setPoints, e.target.value)}
              {...described('points', `${id}-points-hint`)}
              className={cn('question-note', field, border(errors.points))}
            />
            <p id={`${id}-points-hint`} className="mt-1.5 text-[12px] text-muted">
              Up to {LIMITS.keyPoints}. Drills score your answer on them.
            </p>
            {error('points')}
          </div>
          <div className="grid grid-cols-2 gap-3 max-[420px]:grid-cols-1">
            <div>
              <label htmlFor={`${id}-difficulty`} className={label}>
                Difficulty
              </label>
              <select
                id={`${id}-difficulty`}
                value={difficulty}
                onChange={(e) => setDifficulty(e.target.value as Difficulty)}
                className={select}
              >
                {DIFFICULTIES.map((d) => (
                  <option key={d.id} value={d.id}>
                    {d.label}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label htmlFor={`${id}-topic`} className={label}>
                Topic <span className="font-normal text-muted">(optional)</span>
              </label>
              <select
                id={`${id}-topic`}
                value={topic}
                onChange={(e) => setTopic(e.target.value as Chapter | '')}
                className={select}
              >
                <option value="">No topic</option>
                {CHAPTERS.map((c) => (
                  <option key={c} value={c}>
                    {c}
                  </option>
                ))}
              </select>
            </div>
          </div>
        </div>
        <p className="mt-4 text-[12px] text-muted">
          Private to you and saved on this device. With a topic, it’s also listed there.
        </p>

        <div className="mt-5 flex flex-wrap items-center justify-end gap-2">
          <button
            type="button"
            data-close
            className={cn(quietButton, 'min-h-11 px-4 text-[14px] font-medium text-ink')}
          >
            Cancel
          </button>
          <button
            type="submit"
            className={cn(brandButton, 'min-h-11 px-5 text-[14px] font-semibold')}
          >
            {question ? 'Save' : 'Add question'}
          </button>
        </div>
      </form>
    </Modal>
  )
}
