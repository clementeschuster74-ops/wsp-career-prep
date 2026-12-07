import {
  ChevronLeft,
  ChevronRight,
  ListChecks,
  ListPlus,
  Pencil,
  Play,
  Trash2,
  UsersRound,
} from 'lucide-react'
import { useEffect, useId, useRef, useState } from 'react'
import { CoachIcon, Tooltip } from '@/components/questions/MetaIcons'
import { EmptyList, YourList } from '@/components/questions/YourList'
import { ActionMenu } from '@/components/shared/ActionMenu'
import { DialogCard } from '@/components/shared/Modal'
import {
  brandButton,
  primaryButton,
  quietButton,
  secondaryButton,
} from '@/components/shared/buttons'
import { Confirm } from '@/components/report/ProgressMenu'
import { randomId } from '@/lib/analytics'
import {
  LIMITS,
  deleteSet,
  progressWriteGuard,
  saveSet,
  setsByDate,
  toggleInSet,
  useProgress,
} from '@/data/progress'
import { numberOf, questionByNumber, questionsByIds, type Question } from '@/data/questions'
import { ownerFetch } from '@/lib/ownerFetch'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { mockListUrl, setsUrl } from '@/lib/routes'
import { cn } from '@/lib/utils'
// The catalog the Coach's generator checks requests against (as Report a problem sends).
import { catalogVersion } from '../../../runtime/coach/src/data/questionBankCatalog.lock.json'

const countLabel = (n: number) => `${n} ${n === 1 ? 'question' : 'questions'}`

// A set's meta: a checklist icon and how many questions, and the Coach's mark if it made the set.
// The words are tooltips and hidden text.
function SetMeta({ count, by, className }: { count: number; by?: string; className?: string }) {
  return (
    <span className={cn('flex items-center gap-3 text-[13px] text-muted', className)}>
      <Tooltip label={countLabel(count)} side="top-start">
        <span className="flex items-center gap-1.5 tabular-nums">
          <ListChecks aria-hidden="true" className="size-4 text-icon-muted" strokeWidth={2} />
          {count}
          <span className="sr-only"> {count === 1 ? 'question' : 'questions'}</span>
        </span>
      </Tooltip>
      {by === 'ai' && (
        <Tooltip label="Made by the Coach" side="top-start">
          <span className="flex size-4 items-center justify-center">
            <CoachIcon aria-hidden="true" className="size-4 text-icon-muted" strokeWidth={1.5} />
            <span className="sr-only">Made by the Coach</span>
          </span>
        </Tooltip>
      )}
    </span>
  )
}

// Questions' Sets tab: the student's study sets, newest first, or one set (`setId`) as a list in its
// order, stepped through in that order from its questions. Sets are made here (by hand or by the
// Coach) or from a question's … menu.
export function StudySets({ setId }: { setId: string }) {
  const progress = useProgress()
  const role = useRole()
  const [dialog, setDialog] = useState<'new' | 'ai' | 'rename' | 'delete' | null>(null)
  const [quickId, setQuickId] = useState<string | null>(null)
  const sets = setsByDate(progress)
  const set = setId && Object.hasOwn(progress.sets, setId) ? progress.sets[setId] : undefined
  const close = () => setDialog(null)
  const dialogs = (
    <>
      {dialog === 'new' && (
        <NameDialog
          title="New set"
          onSave={(name) => navigate(setsUrl(saveSet({ name }).id))}
          onClose={close}
        />
      )}
      {dialog === 'ai' && <AISetDialog onClose={close} />}
      {dialog === 'rename' && set && (
        <NameDialog
          title="Rename set"
          name={set.name}
          onSave={(name) => saveSet({ id: set.id, name })}
          onClose={close}
        />
      )}
      {dialog === 'delete' && set && (
        <Confirm
          title={`Delete “${set.name}”?`}
          action="Delete"
          onConfirm={() => {
            deleteSet(set.id)
            navigate(setsUrl(''), { replace: true })
          }}
          onClose={close}
        >
          The set goes; its questions, and your marks and notes on them, stay.
        </Confirm>
      )}
    </>
  )
  const action = cn(primaryButton, 'min-h-11 px-5 text-[14px]')
  const newButton = (className: string) => (
    <button type="button" onClick={() => setDialog('new')} className={className}>
      New set
    </button>
  )
  const aiButton = (className: string) => (
    <button type="button" onClick={() => setDialog('ai')} className={className}>
      Make a set with AI
    </button>
  )

  if (setId) {
    const questions = set ? questionsByIds(set.items) : []
    // A mock asks the bank's questions; the student's own (MY-1…) can't be asked in one.
    const askable = questions.flatMap((x) => (questionByNumber(x.number) ? x.number : []))
    return (
      <div className="enter-fade mt-4">
        <button
          type="button"
          onClick={() => navigate(setsUrl(''))}
          className="-ml-1.5 flex h-11 items-center gap-1.5 rounded-full pr-3 pl-1.5 text-[13.5px] font-medium text-muted transition-colors hover:bg-row hover:text-ink-strong"
        >
          <ChevronLeft aria-hidden="true" className="size-4" strokeWidth={2} />
          All sets
        </button>
        {!set ? (
          <EmptyList title="This set no longer exists" />
        ) : (
          <>
            {/* The set's name with its menu, then its two ways to practice: a row of their own, so
                they stay together on a phone */}
            <div className="mt-2 flex items-start gap-3">
              <div className="min-w-0 flex-1">
                <h2 className="text-[20px] leading-7 font-semibold tracking-[-0.02em] break-words text-ink-strong">
                  {set.name}
                </h2>
                <SetMeta count={questions.length} by={set.by} className="mt-1" />
              </div>
              <ActionMenu
                label="Set actions"
                className="text-icon-muted hover:text-ink-strong"
                actions={[
                  { icon: Pencil, label: 'Rename…', onSelect: () => setDialog('rename') },
                  { icon: Trash2, label: 'Delete…', onSelect: () => setDialog('delete') },
                ]}
              />
            </div>
            <div className="mt-3 flex flex-wrap items-center gap-2 empty:hidden">
              {questions.length > 0 && (
                <button
                  type="button"
                  onClick={() => navigate(setsUrl(set.id, questions[0].number))}
                  className={cn(primaryButton, 'min-h-11 px-4 text-[13.5px]')}
                >
                  <Play aria-hidden="true" className="size-3.5" strokeWidth={2} />
                  Practice in order
                </button>
              )}
              {askable.length > 0 && (
                <button
                  type="button"
                  onClick={() => navigate(mockListUrl(set.name, askable))}
                  className={cn(secondaryButton, 'min-h-11 px-4 text-[13.5px]')}
                >
                  <UsersRound aria-hidden="true" className="size-3.5" strokeWidth={2} />
                  Mock interview
                </button>
              )}
            </div>
            {questions.length === 0 ? (
              <EmptyList
                title="No questions in this set yet"
                action={
                  <button type="button" onClick={() => navigate('/questions')} className={action}>
                    Browse questions
                  </button>
                }
              >
                Open any question and choose Add to set from its ⋯ menu.
              </EmptyList>
            ) : (
              <YourList
                label={set.name}
                role={role}
                questions={questions}
                quickId={quickId}
                onQuickToggle={setQuickId}
                onOpen={(x) => navigate(setsUrl(set.id, x.number), { state: { fromList: true } })}
              />
            )}
          </>
        )}
        {dialogs}
      </div>
    )
  }

  return (
    <>
      {sets.length === 0 ? (
        <EmptyList
          icon={ListPlus}
          title="No study sets yet"
          action={
            <div className="flex flex-wrap items-center justify-center gap-2">
              {newButton(cn(secondaryButton, 'min-h-11 px-5 text-[14px]'))}
              {aiButton(action)}
            </div>
          }
        />
      ) : (
        <div className="enter-fade">
          <div className="mt-5 flex flex-wrap items-center justify-end gap-2">
            {newButton(cn(secondaryButton, 'min-h-11 px-4 text-[13.5px]'))}
            {aiButton(cn(primaryButton, 'min-h-11 px-4 text-[13.5px]'))}
          </div>
          <ul
            aria-label="Your sets"
            className="mt-5 divide-y divide-card-border border-y border-card-border"
          >
            {sets.map((s) => (
              <li
                key={s.id}
                className="relative flex items-center gap-1 px-3 transition-colors hover:bg-row"
              >
                {/* Laid out like a question's row: the title, its meta line, the chevron */}
                <button
                  type="button"
                  onClick={() => navigate(setsUrl(s.id))}
                  className="mr-2 min-w-0 flex-1 py-5 text-left after:absolute after:inset-0"
                >
                  <span className="block text-[15px] leading-[1.55] font-medium break-words text-ink-strong">
                    {s.name}
                  </span>
                  <SetMeta count={questionsByIds(s.items).length} by={s.by} className="mt-0.5" />
                </button>
                <span className="flex size-11 shrink-0 items-center justify-center text-icon-muted">
                  <ChevronRight aria-hidden="true" className="size-5" strokeWidth={1.75} />
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
      {dialogs}
    </>
  )
}

const field =
  'block w-full rounded-lg border border-control-border bg-surface px-3 text-[14px] text-ink placeholder:text-placeholder'
const label = 'block text-[13px] font-semibold text-ink-strong'
const cancelButton = cn(quietButton, 'min-h-11 px-4 text-[14px] font-medium text-ink')

// New set or Rename: one name field.
function NameDialog({
  title,
  name = '',
  onSave,
  onClose,
}: {
  title: string
  name?: string
  onSave: (name: string) => void
  onClose: () => void
}) {
  const [draft, setDraft] = useState(name)
  const id = useId()
  return (
    <DialogCard
      title={title}
      onClose={onClose}
      onSubmit={() => {
        if (!draft.trim()) return
        onSave(draft.trim())
        onClose()
      }}
    >
      <label htmlFor={id} className={cn(label, 'mt-3')}>
        Name
      </label>
      <input
        id={id}
        value={draft}
        required
        maxLength={LIMITS.name}
        placeholder="e.g. Before Friday’s superday"
        onChange={(e) => setDraft(e.target.value)}
        className={cn(field, 'mt-1.5 min-h-11')}
      />
      <div className="mt-5 flex flex-wrap justify-end gap-2">
        <button type="button" data-close className={cancelButton}>
          Cancel
        </button>
        <button
          type="submit"
          className={cn(brandButton, 'min-h-11 px-5 text-[14px] font-semibold')}
        >
          Save
        </button>
      </div>
    </DialogCard>
  )
}

// "Add to set…" from a question's … menu: every set with a checkbox (checking adds the question at
// the set's end, unchecking takes it out, at once), and a new set made with this question in it.
export function AddToSetDialog({ question, onClose }: { question: Question; onClose: () => void }) {
  const progress = useProgress()
  const sets = setsByDate(progress)
  const [name, setName] = useState('')
  const nameId = useId()
  return (
    <DialogCard
      title={`Add ${numberOf(question)} to a set`}
      onClose={onClose}
      onSubmit={() => {
        if (!name.trim()) return
        saveSet({ name: name.trim(), items: [question.id] })
        setName('')
      }}
    >
      {sets.length > 0 && (
        <fieldset className="mt-2">
          <legend className="sr-only">Your sets</legend>
          {sets.map((s) => (
            <label
              key={s.id}
              className="-mx-2 flex min-h-11 cursor-pointer items-center gap-3 rounded-lg px-2 text-[14px] text-ink hover:bg-row"
            >
              <input
                type="checkbox"
                checked={s.items.includes(question.id)}
                onChange={() => toggleInSet(s.id, question.id)}
                className="size-4 shrink-0 accent-(--color-brand)"
              />
              <span className="min-w-0 flex-1 break-words">{s.name}</span>
              <span className="shrink-0 text-[13px] text-muted tabular-nums">
                {countLabel(s.items.length)}
              </span>
            </label>
          ))}
        </fieldset>
      )}
      <label htmlFor={nameId} className={cn(label, 'mt-4')}>
        New set
      </label>
      <div className="mt-1.5 flex gap-2">
        <input
          id={nameId}
          value={name}
          maxLength={LIMITS.name}
          placeholder="Name it"
          onChange={(e) => setName(e.target.value)}
          className={cn(field, 'min-h-11 min-w-0 flex-1')}
        />
        <button
          type="submit"
          className={cn(secondaryButton, 'min-h-11 shrink-0 px-4 text-[14px] font-medium')}
        >
          Add
        </button>
      </div>
      <div className="mt-5 flex justify-end">
        <button type="button" data-close className={cn(primaryButton, 'min-h-11 px-5 text-[14px]')}>
          Done
        </button>
      </div>
    </DialogCard>
  )
}

// "Make a set with AI": the Coach's study-playlist generator (runtime/coach/scripts/
// study-playlist-generation.mjs, through the workspace gateway) picks questions from the bank for a
// description and orders them from foundations to advanced. Nothing is saved unless it answers with
// a set; every failure says so plainly.
const MIXES = [
  ['technical', 'Technical'],
  ['full-interview', 'Full interview'],
  ['behavioral', 'Behavioral & fit'],
] as const
type Mix = (typeof MIXES)[number][0]
const SIZES = [10, 20, 30]
const MAX_DESCRIPTION = 1000
const UNREACHABLE =
  'Couldn’t reach the Coach, so no set was made. Check your connection and try again, or add questions to a set yourself.'
const FAILED: Record<string, string> = {
  unavailable:
    'The Coach’s AI isn’t available right now, so no set was made. Try again later, or add questions to a set yourself.',
  forbidden:
    'The Coach’s AI isn’t available right now, so no set was made. Try again later, or add questions to a set yourself.',
  rate_limited: 'The Coach is busy. Wait a minute and try again.',
  insufficient_candidates:
    'Not enough questions match that. Describe it more broadly, or ask for fewer questions.',
  stale_catalog:
    'The Coach is using a different version of the questions. Reload the page and try again.',
}

async function generateSet(
  description: string,
  count: number,
  kind: Mix,
  signal?: AbortSignal,
): Promise<{ name: string; items: string[] }> {
  let res: Response
  try {
    res = await ownerFetch('/coach-api/study-playlists/generate', {
      method: 'POST',
      headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
      body: JSON.stringify({
        schemaVersion: 1,
        requestId: randomId(),
        description,
        count,
        shape: { kind },
        catalogVersion,
      }),
      credentials: 'same-origin',
      cache: 'no-store',
      // The server gives the AI 120 s; past that the request is lost, so stop waiting and say so.
      signal: AbortSignal.any([AbortSignal.timeout(150_000), ...(signal ? [signal] : [])]),
    })
  } catch (e) {
    if (signal?.aborted) throw e
    throw new Error(UNREACHABLE)
  }
  const body = (await res.json().catch(() => null)) as {
    title?: unknown
    questionIds?: unknown
    code?: unknown
  } | null
  if (!body) throw new Error(UNREACHABLE)
  if (!res.ok) throw new Error(FAILED[String(body.code)] ?? FAILED.unavailable)
  // The Coach names questions by number (ACC-12); sets keep the app's ids.
  const items = Array.isArray(body.questionIds)
    ? body.questionIds.flatMap((n) => (typeof n === 'string' && questionByNumber(n)?.id) || [])
    : []
  if (typeof body.title !== 'string' || !items.length)
    throw new Error('The Coach’s answer couldn’t be read, so no set was made. Try again.')
  return { name: body.title, items }
}

export function AISetDialog({ onClose }: { onClose: () => void }) {
  const [description, setDescription] = useState('')
  const [count, setCount] = useState(SIZES[0])
  const [mix, setMix] = useState<Mix>('technical')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const ids = { description: useId(), count: useId(), mix: useId() }
  const request = useRef<AbortController | null>(null)
  useEffect(() => () => request.current?.abort(), [])
  return (
    <DialogCard
      title="Make a set with AI"
      onClose={onClose}
      onSubmit={async () => {
        if (busy || !description.trim()) return
        setBusy(true)
        setError('')
        request.current = new AbortController()
        // The request can take minutes; a reset meanwhile must not be undone by the save.
        const valid = progressWriteGuard()
        try {
          const made = await generateSet(description.trim(), count, mix, request.current.signal)
          if (!valid()) return onClose()
          const set = saveSet({ ...made, by: 'ai' })
          onClose()
          navigate(setsUrl(set.id))
        } catch (e) {
          if (request.current?.signal.aborted) return
          setError((e as Error).message)
          setBusy(false)
        }
      }}
    >
      <label htmlFor={ids.description} className={cn(label, 'mt-3')}>
        What do you want to practice?
      </label>
      <textarea
        id={ids.description}
        value={description}
        required
        rows={3}
        maxLength={MAX_DESCRIPTION}
        placeholder="e.g. LBO basics for a first-round interview"
        onChange={(e) => setDescription(e.target.value)}
        className={cn(field, 'mt-1.5 resize-y py-2.5 leading-normal')}
      />
      <div className="mt-4 flex flex-wrap gap-3">
        <div className="min-w-[120px] flex-1">
          <label htmlFor={ids.count} className={label}>
            Questions
          </label>
          <select
            id={ids.count}
            value={count}
            onChange={(e) => setCount(Number(e.target.value))}
            className={cn(field, 'mt-1.5 min-h-11')}
          >
            {SIZES.map((n) => (
              <option key={n} value={n}>
                {n}
              </option>
            ))}
          </select>
        </div>
        <div className="min-w-[160px] flex-[2]">
          <label htmlFor={ids.mix} className={label}>
            Mix
          </label>
          <select
            id={ids.mix}
            value={mix}
            onChange={(e) => setMix(e.target.value as Mix)}
            className={cn(field, 'mt-1.5 min-h-11')}
          >
            {MIXES.map(([id, name]) => (
              <option key={id} value={id}>
                {name}
              </option>
            ))}
          </select>
        </div>
      </div>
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
          {busy ? 'Making your set…' : 'Make set'}
        </button>
      </div>
      <p aria-live="polite" className="sr-only">
        {busy ? 'Making your set…' : ''}
      </p>
    </DialogCard>
  )
}
