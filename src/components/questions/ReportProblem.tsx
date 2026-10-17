import { useId, useRef, useState } from 'react'
import { DialogCard } from '@/components/shared/Modal'
import { numberOf } from '@/data/questionCatalog'
import type { Question } from '@/data/questionMeta'
import { cn } from '@/lib/utils'
import { brandButton, primaryButton, quietButton } from '@/components/shared/buttons'
// The question catalog a question report names, as the Coach's own Flag does (the Coach is built
// from the same questions).
import { catalogVersion } from '../../../runtime/coach/src/data/questionBankCatalog.lock.json'

// "Report a problem" goes to the workspace gateway, which keeps every report for the owner
// (resume-builder/reports.py). On a question card it's about that question; from the profile menu
// it's about anything else in the app, sent with the page it came from. Both use the shape the
// Coach's own Flag sends, and the gateway checks the reasons.
const REASONS = {
  question: [
    ['incorrect', 'Incorrect answer'],
    ['unclear', 'Unclear wording or explanation'],
    ['typo', 'Typo or broken formatting'],
    ['classification', 'Wrong topic or difficulty'],
    ['other', 'Something else'],
  ],
  app: [
    ['bug', 'Something’s broken'],
    ['confusing', 'Something’s confusing'],
    ['suggestion', 'A suggestion'],
    ['other', 'Something else'],
  ],
} as const
type Reason = (typeof REASONS)[keyof typeof REASONS][number][0]
const MAX_NOTE = 1000
const ENDPOINT = '/api/reports'
const PSEUDONYM_KEY = 'wsp-report-pseudonym'

// A random ID for this browser, so the service can tell repeat reports apart without knowing who
// sent them. A fresh one each time where storage is blocked.
function pseudonym() {
  try {
    const saved = localStorage.getItem(PSEUDONYM_KEY)
    if (saved) return saved
    const id = crypto.randomUUID()
    localStorage.setItem(PSEUDONYM_KEY, id)
    return id
  } catch {
    return crypto.randomUUID()
  }
}

type ReportResult = 'sent' | 'unavailable' | 'rate-limited' | 'rejected' | 'network'

// Sends one report and says how it went. Only the service's own "accepted" (or "already have it")
// counts as sent; anything else is a failure, never a quiet success.
async function sendReport(
  question: Question | undefined,
  reason: Reason,
  details: string,
  id: string,
): Promise<ReportResult> {
  let res: Response
  try {
    res = await fetch(ENDPOINT, {
      method: 'POST',
      headers: {
        Accept: 'application/json',
        'Content-Type': 'application/json',
        'Idempotency-Key': id,
      },
      body: JSON.stringify({
        protocolVersion: 1,
        report: {
          clientSubmissionId: id,
          ...(question
            ? {
                targetType: 'question',
                targetId: question.number,
                reportCatalogVersion: catalogVersion,
              }
            : { targetType: 'app', targetId: location.pathname }),
          reason,
          details,
          clientCreatedAt: new Date().toISOString(),
          deliveryPseudonym: pseudonym(),
        },
        client: { application: 'wsp-interview-prep', version: '1.0.0' },
      }),
      credentials: 'same-origin',
      signal: AbortSignal.timeout(15_000),
    })
  } catch {
    return 'network'
  }
  const body: unknown = await res.json().catch(() => null)
  const status = body && typeof body === 'object' && 'status' in body ? body.status : null
  if (
    (res.status === 201 && status === 'accepted') ||
    (res.status === 409 && status === 'duplicate')
  )
    return 'sent'
  if (res.status === 429) return 'rate-limited'
  if (res.status === 400 || res.status === 422) return 'rejected'
  // Not set up here (503), no gateway in front (404), or the service is down
  return 'unavailable'
}

const FAILED: Record<Exclude<ReportResult, 'sent'>, string> = {
  unavailable: 'Reporting isn’t available here right now. Try again later.',
  'rate-limited': 'Too many reports from this browser for now. Try again later.',
  rejected: 'The report service didn’t accept it. Check the note and try again.',
  network: 'Check your connection and try again.',
}

// A small form: what's wrong, a note (optional for a question, needed otherwise), Send. It says
// plainly whether the report went.
export function ReportDialog({ question, onClose }: { question?: Question; onClose: () => void }) {
  const [reason, setReason] = useState<Reason | null>(null)
  const [note, setNote] = useState('')
  const [state, setState] = useState<'idle' | 'sending' | ReportResult>('idle')
  // One ID per report as written, so a retry of the same report isn't counted twice.
  const submission = useRef<{ key: string; id: string } | null>(null)
  const noteId = useId()
  const hintId = useId()
  const id = question && numberOf(question)

  return (
    <DialogCard
      title={id ? `Report a problem with ${id}` : 'Report a problem'}
      width={440}
      onClose={onClose}
    >
      {state === 'sent' ? (
        <>
          <p role="status" className="mt-2 text-[14px] leading-relaxed text-ink">
            Report sent. {id ? `Thanks for flagging ${id}.` : 'Thanks for letting us know.'}
          </p>
          <div className="mt-5 flex justify-end">
            {/* Send is gone, so focus moves here rather than falling out of the dialog */}
            <button
              type="button"
              autoFocus
              data-close
              className={cn(primaryButton, 'min-h-11 px-5 text-[14px]')}
            >
              Done
            </button>
          </div>
        </>
      ) : (
        <form
          className="mt-3"
          onSubmit={async (e) => {
            e.preventDefault()
            if (!reason || state === 'sending') return
            const key = `${reason}\n${note}`
            if (submission.current?.key !== key)
              submission.current = { key, id: crypto.randomUUID() }
            setState('sending')
            setState(await sendReport(question, reason, note.trim(), submission.current.id))
          }}
        >
          <fieldset>
            <legend className="text-[13px] font-semibold text-ink-strong">What’s wrong?</legend>
            <div className="mt-1.5">
              {REASONS[question ? 'question' : 'app'].map(([value, label]) => (
                <label
                  key={value}
                  className="-mx-2 flex min-h-11 cursor-pointer items-center gap-3 rounded-lg px-2 text-[14px] text-ink hover:bg-row"
                >
                  <input
                    type="radio"
                    name="reason"
                    value={value}
                    required
                    checked={reason === value}
                    onChange={() => setReason(value)}
                    className="size-4 accent-(--color-brand)"
                  />
                  {label}
                </label>
              ))}
            </div>
          </fieldset>
          <label htmlFor={noteId} className="mt-4 block text-[13px] font-semibold text-ink-strong">
            {question ? (
              <>
                Note <span className="font-normal text-muted">(optional)</span>
              </>
            ) : (
              'What happened?'
            )}
          </label>
          <textarea
            id={noteId}
            value={note}
            required={!question}
            maxLength={MAX_NOTE}
            rows={3}
            aria-describedby={hintId}
            onChange={(e) => setNote(e.target.value)}
            className="mt-1.5 block w-full resize-y rounded-lg border border-control-border bg-surface px-3 py-2 text-[14px] leading-normal text-ink placeholder:text-placeholder"
          />
          <p id={hintId} className="mt-1.5 text-[12px] text-muted">
            Up to {MAX_NOTE} characters. Leave out names and anything confidential.
          </p>

          {state !== 'idle' && state !== 'sending' && (
            <p role="alert" className="mt-4 text-[13px] leading-snug text-weak">
              Couldn’t send the report. {FAILED[state]}
            </p>
          )}
          <div className="mt-5 flex justify-end gap-2">
            <button
              type="button"
              data-close
              className={cn(quietButton, 'min-h-11 px-4 text-[14px] font-medium text-ink')}
            >
              Cancel
            </button>
            <button
              type="submit"
              aria-disabled={state === 'sending' || undefined}
              className={cn(
                brandButton,
                'min-h-11 px-5 text-[14px] font-semibold',
                state === 'sending' && 'opacity-70',
              )}
            >
              {state === 'sending' ? 'Sending…' : 'Send'}
            </button>
          </div>
        </form>
      )}
    </DialogCard>
  )
}
