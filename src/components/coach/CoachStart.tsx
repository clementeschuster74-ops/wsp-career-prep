import { ArrowRight } from 'lucide-react'
import { lazy, Suspense, useId, useRef, useState, type ReactNode } from 'react'
import { CoachMark } from '@/components/shared/CoachMark'
import { AIComposer } from '@/components/shared/AIComposer'
import { Breadcrumb } from '@/components/shared/Breadcrumb'
import { RolePicker } from '@/components/shared/RolePicker'
import { StudyHome } from '@/components/home/StudyHome'
import { matchingLessons } from '@/data/sessions'
import { openCoach } from '@/lib/coachBridge'
import { COACH_MODES, goTo, openMockSetup, type CoachMode } from '@/lib/coachMode'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { useSpeech } from '@/lib/speech'
import { ModeChip } from './ModeChip'

// Mock interview's page reads the question bank, so it loads when opened.
const MockHome = lazy(() =>
  import('@/components/mock/MockHome').then((m) => ({ default: m.MockHome })),
)

const ADDABLE: CoachMode[] = ['study', 'mock']

// The AI Coach start screen (/coach, plain Ask) and the Study and Mock interview pages
// (/sessions, /mock-interviews): a centred heading, one composer, and below it what helps in that
// mode. On the start screen Study or Mock interview can be added to the composer (a chip beside the
// field; × or Backspace in an empty field takes it off again). Sending: Ask hands the message to the
// Coach, Study searches its sessions, Mock interview starts the coordinator with it.
export function CoachStart({
  page,
  query = '',
  onOpenLesson,
}: {
  page: 'coach' | 'study' | 'mock'
  // Study's search, kept in the address (?q=).
  query?: string
  onOpenLesson: (id: string) => void
}) {
  const [added, setAdded] = useState<CoachMode | null>(null)
  const mode: CoachMode = page === 'coach' ? (added ?? 'ask') : page
  const [typed, setTyped] = useState('')
  const [notice, setNotice] = useState('')
  const speech = useSpeech()
  const role = useRole()
  const field = useRef<HTMLTextAreaElement>(null)
  const m = COACH_MODES[mode]
  // On Study's page what's typed is its search.
  const draft = page === 'study' ? query : typed
  const setDraft = (value: string) => {
    setNotice('')
    if (page === 'study')
      navigate(`/sessions${value ? `?q=${encodeURIComponent(value)}` : ''}`, { replace: true })
    else setTyped(value)
  }
  const text = (speech.listening ? speech.transcript : draft).trim()

  const add = (next: CoachMode | null) => {
    setAdded(next)
    setNotice('')
    requestAnimationFrame(() => field.current?.focus())
  }
  const remove = () => (page === 'coach' ? add(null) : goTo('/coach'))
  const send = () => {
    speech.stop()
    if (mode === 'ask') return text && openCoach({ kind: 'ask', text })
    if (mode === 'mock') return text ? openMockSetup(undefined, text) : goTo('/mock-interviews')
    if (page === 'coach') return goTo(`/sessions${text ? `?q=${encodeURIComponent(text)}` : ''}`)
    const best = matchingLessons(text)[0]
    if (best) onOpenLesson(best.id)
    else if (text)
      setNotice(`No study session matches “${text}”. Try another topic, or browse all sessions.`)
  }
  const attach = {
    label: 'Attach a question from the bank',
    onClick: () => openCoach({ kind: 'attach' }),
  }
  const actions =
    page === 'coach'
      ? [...ADDABLE.map((id) => ({ label: COACH_MODES[id].add, onClick: () => add(id) })), attach]
      : page === 'study'
        ? [{ label: 'Browse all sessions', onClick: () => goTo('/sessions?show=all') }]
        : [{ label: 'Set up an interview step by step', onClick: () => openMockSetup() }]

  return (
    <div className="coach-start mx-auto max-w-[1120px] pb-16">
      {page === 'coach' ? (
        <header className="ai-workspace-heading pt-6">
          <h1 className="flex items-center gap-3">
            <CoachMark />
            AI Coach
          </h1>
          <RolePicker />
        </header>
      ) : (
        <div className="pt-3">
          <Breadcrumb mode={mode}>
            {/* On phones the role is set on the AI Coach start screen or Progress */}
            <span className="ml-auto max-[600px]:hidden">
              <RolePicker />
            </span>
          </Breadcrumb>
        </div>
      )}
      <div className="mx-auto max-w-[760px]">
        {/* Keyed on the mode, so the copy fades in again when it changes. */}
        <div key={mode} className="coach-start-intro">
          {page === 'coach' ? <h2>{m.heading}</h2> : <h1>{m.heading}</h1>}
          <p>{m.sub(role)}</p>
        </div>
        <div
          className="coach-start-composer"
          data-menu={page === 'coach' || undefined}
          onKeyDown={(event) => {
            if (event.target !== field.current || text) return
            // Backspace in an empty field takes the added mode off; Enter opens its page.
            if (event.key === 'Backspace' && mode !== 'ask') {
              event.preventDefault()
              remove()
            } else if (event.key === 'Enter' && !event.shiftKey && page === 'coach' && added) send()
          }}
        >
          <AIComposer
            inputRef={field}
            label={`${m.name} message`}
            placeholder={m.placeholder}
            value={speech.listening ? speech.transcript : draft}
            onChange={setDraft}
            onSend={send}
            dictating={speech.listening}
            onDictate={() => {
              if (speech.listening) {
                speech.stop()
                setDraft(speech.transcript)
              } else speech.start(draft)
            }}
            error={notice || speech.error}
            actions={actions}
            mode={mode === 'ask' ? undefined : <ModeChip mode={mode} onRemove={remove} />}
          />
        </div>
        {page === 'coach' ? (
          !added && (
            <div
              className="mt-6 flex flex-wrap justify-center gap-2.5"
              role="group"
              aria-label="Add a mode"
            >
              {ADDABLE.map((id) => {
                const a = COACH_MODES[id]
                return (
                  <button
                    key={id}
                    type="button"
                    className="coach-start-chip"
                    onClick={() => add(id)}
                  >
                    <a.icon className="size-4 text-brand" strokeWidth={2} aria-hidden="true" />
                    {a.add}
                  </button>
                )
              })}
            </div>
          )
        ) : page === 'study' ? (
          <StudyHome query={text} onOpen={onOpenLesson} />
        ) : (
          <Suspense fallback={<p className="mt-11 text-[13px] text-muted">Loading interviews…</p>}>
            <MockHome />
          </Suspense>
        )}
      </div>
    </div>
  )
}

export function StartSection({
  title,
  action,
  children,
}: {
  title: string
  action?: ReactNode
  children: ReactNode
}) {
  const id = useId()
  return (
    <section className="coach-start-section" aria-labelledby={id}>
      <div className="mb-2.5 flex items-baseline justify-between gap-3">
        <h2 id={id} className="text-[13px] font-semibold text-card-body">
          {title}
        </h2>
        {action}
      </div>
      {children}
    </section>
  )
}

// A past or unfinished mock interview to pick up.
export function StartRow({
  title,
  detail,
  onClick,
}: {
  title: string
  detail: string
  onClick: () => void
}) {
  return (
    <button type="button" onClick={onClick} className="coach-start-row">
      <span className="min-w-0 flex-1">
        <span className="block truncate text-[14px] font-semibold text-ink-strong">{title}</span>
        <span className="block text-[12.5px] text-card-body">{detail}</span>
      </span>
      <ArrowRight className="size-4 shrink-0 text-icon-muted" strokeWidth={2} aria-hidden="true" />
    </button>
  )
}
