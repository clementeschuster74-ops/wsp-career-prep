import { useId, useRef, useState, type ClipboardEvent, type KeyboardEvent } from 'react'
import { DialogCard } from '@/components/shared/Modal'
import { brandButton, quietButton } from '@/components/shared/buttons'
import { CHAPTERS, type Chapter } from '@/data/curriculum'
import { isWatchOut } from '@/data/drill'
import { LIMITS, saveMine, type MyQuestion } from '@/data/progress'
import { DIFFICULTIES, type Difficulty } from '@/data/questionMeta'
import { cn } from '@/lib/utils'

// Key points as the field shows them: one "• " line each. Saved, they're plain strings. A typed
// "-" or "*" is a bullet only before a space, so "-5% revenue" keeps its minus.
const BULLET = '• '
const unbullet = (line: string) => line.replace(/^\s*(?:•\s*|[*-](?:\s+|$))/, '')
const bulleted = (text: string) =>
  text &&
  text
    .split('\n')
    .map((line) => BULLET + unbullet(line))
    .join('\n')
const pointsOf = (text: string) =>
  text
    .split('\n')
    .map((line) => unbullet(line).trim())
    .filter(Boolean)

// Add question (or Edit question on one's card): the student's own question, over the page like
// Leave a note. The wording, an answer and key points (a bulleted list, one to five: drills score
// on them) are needed; the difficulty and a topic shape how it's drilled and where else it's listed.
export function MyQuestionDialog({
  question,
  onClose,
}: {
  question?: MyQuestion
  onClose: () => void
}) {
  const [q, setQ] = useState(question?.q ?? '')
  const [a, setA] = useState(question?.a ?? '')
  const [points, setPoints] = useState(bulleted(question?.keyPoints.join('\n') ?? ''))
  const [difficulty, setDifficulty] = useState<Difficulty>(question?.difficulty ?? 'medium')
  const [topic, setTopic] = useState<Chapter | ''>(question?.topic ?? '')
  const [errors, setErrors] = useState<Partial<Record<'q' | 'a' | 'points', string>>>({})
  const [failed, setFailed] = useState('')
  const id = useId()
  const title = question ? `Edit ${question.number}` : 'Add a question'

  const saving = useRef(false)
  const save = async () => {
    if (saving.current) return
    const keyPoints = pointsOf(points)
    const found = {
      ...(!q.trim() && { q: 'Write the question.' }),
      ...(!a.trim() && { a: 'Write the answer you’d want to give.' }),
      // Drills score the answer on its key points, so one that isn't a "Watch out:" is needed.
      ...(!keyPoints.some((p) => !isWatchOut(p))
        ? { points: 'Add at least one key point: drills score your answer on them.' }
        : keyPoints.length > LIMITS.keyPoints
          ? { points: `Up to ${LIMITS.keyPoints} key points, one per bullet.` }
          : keyPoints.some((p) => p.length > LIMITS.point) && {
              points: `Keep each key point under ${LIMITS.point} characters.`,
            }),
    }
    setErrors(found)
    const first = Object.keys(found)[0]
    if (first) return document.getElementById(`${id}-${first}`)?.focus()
    saving.current = true
    setFailed('')
    try {
      await saveMine({ id: question?.id, q, a, keyPoints, difficulty, ...(topic && { topic }) })
      onClose()
    } catch (e) {
      // The fields keep what was typed, so trying again needs nothing retyped.
      setFailed(
        e instanceof Error && e.message ? e.message : 'This question couldn’t be saved. Try again.',
      )
    } finally {
      saving.current = false
    }
  }

  // Editing a field clears its error.
  const edit = (key: keyof typeof errors, set: (v: string) => void, value: string) => {
    set(value)
    setErrors(({ [key]: _gone, ...rest }) => rest)
  }

  // Key points are a bulleted list: Enter starts the next bullet, Backspace on an empty one removes
  // it, and pasted lines (bulleted with •, - or * or not) become bullets.
  const pointsKeys = (e: KeyboardEvent<HTMLTextAreaElement>) => {
    const el = e.currentTarget
    const { selectionStart: start, selectionEnd: end, value } = el
    const lineStart = value.lastIndexOf('\n', start - 1) + 1
    if (e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) {
      el.setRangeText(`\n${BULLET}`, start, end, 'end')
    } else if (e.key === 'Backspace' && start === end && value.slice(lineStart, start) === BULLET) {
      // The bullet goes with its line break: the one before it, or for the first, the one after.
      if (lineStart) el.setRangeText('', lineStart - 1, start, 'end')
      else el.setRangeText('', 0, start + (value[start] === '\n' ? 1 : 0), 'end')
    } else return
    e.preventDefault()
    edit('points', setPoints, el.value)
  }
  const pastePoints = (e: ClipboardEvent<HTMLTextAreaElement>) => {
    const el = e.currentTarget
    const lines = e.clipboardData.getData('text').trim().split(/\r?\n/).map(unbullet)
    e.preventDefault()
    el.setRangeText(lines.join(`\n${BULLET}`), el.selectionStart, el.selectionEnd, 'end')
    edit('points', setPoints, bulleted(el.value))
  }

  const field =
    'mt-1.5 block w-full rounded-lg border bg-surface px-3 py-2.5 text-[14px] leading-normal text-ink placeholder:text-placeholder'
  const border = (bad?: string) => (bad ? 'border-weak' : 'border-control-border')
  const select =
    'mt-1.5 block min-h-11 w-full truncate rounded-lg border border-control-border bg-surface pl-3 text-[14px] text-ink hover:border-card-border-hover'
  const label = 'block text-[13px] font-semibold text-ink-strong'
  // An error under its field, read out with it.
  const error = (key: keyof typeof errors) =>
    errors[key] && (
      <p id={`${id}-${key}-error`} className="mt-1.5 text-[13px] text-weak">
        {errors[key]}
      </p>
    )
  const described = (key: keyof typeof errors, hint?: string) => ({
    'aria-invalid': !!errors[key],
    'aria-describedby':
      [hint, errors[key] && `${id}-${key}-error`].filter(Boolean).join(' ') || undefined,
  })

  return (
    <DialogCard title={title} width={560} noValidate onSubmit={save} onClose={onClose}>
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
            Key points
          </label>
          <textarea
            id={`${id}-points`}
            value={points}
            rows={3}
            placeholder={`${BULLET}What the interviewer listens for`}
            onFocus={() => points || setPoints(BULLET)}
            // Left with only empty bullets, it shows its placeholder again
            onBlur={() => pointsOf(points).length || setPoints('')}
            onKeyDown={pointsKeys}
            onPaste={pastePoints}
            onChange={(e) => edit('points', setPoints, bulleted(e.target.value))}
            {...described('points', `${id}-points-hint`)}
            className={cn('question-note', field, border(errors.points))}
          />
          <p id={`${id}-points-hint`} className="sr-only">
            At least one and up to {LIMITS.keyPoints}, one per bullet. Drills score your answer on
            them.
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

      {failed && (
        <p role="alert" className="mt-4 text-[13px] break-words text-weak">
          {failed}
        </p>
      )}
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
    </DialogCard>
  )
}
