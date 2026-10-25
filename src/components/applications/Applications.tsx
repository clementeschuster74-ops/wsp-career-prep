import { BriefcaseBusiness, ChevronDown, ExternalLink, Plus } from 'lucide-react'
import { useId, useState } from 'react'
import { ApplicationDialog } from './ApplicationDialog'
import { Confirm } from '@/components/report/ProgressMenu'
import { ListSearch } from '@/components/shared/ListSearch'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import { segmentTab, segmentTrack, useSegmentFade } from '@/components/shared/segmented'
import {
  removeApplication,
  saveApplication,
  STAGES,
  useApplications,
  type Application,
  type Stage,
} from '@/data/applications'
import { FIRM_GROUPS, firmKey, listedFirm, type FirmGroupId } from '@/data/firms'
import { daysUntil } from '@/lib/goals'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn, rovingTabs } from '@/lib/utils'

// The application tracker: the banks a student applies to, grouped Bulge Bracket, Elite
// Boutique, Middle Market, then More banks (folded until opened) and the firms they added
// themselves. Each row is a firm (or one application at it) with its status, set right there;
// the row opens the rest (role, dates, posting, notes). Above: how many are at each stage, which
// also picks what's shown, then search and sort. What's shown, the search and the sort are in the
// URL (/applications?show=interview&sort=next&q=lazard), like the Question Bank's filters.

type Show = 'all' | 'mine' | Exclude<Stage, 'not-applied'>
const SORTS = [
  { id: 'firm', label: 'Firm A–Z' },
  { id: 'stage', label: 'Furthest along' },
  { id: 'next', label: 'Next date' },
  { id: 'updated', label: 'Last updated' },
] as const
type SortId = (typeof SORTS)[number]['id']
type View = { show: Show; sort: SortId; q: string }

const viewUrl = ({ show, sort, q }: View) => {
  const params = new URLSearchParams({
    ...(show !== 'all' && { show }),
    ...(sort !== 'firm' && { sort }),
    ...(q && { q }),
  })
  return `${PAGE_PATH.applications}${params.size ? `?${params}` : ''}`
}

// A row: a listed firm not tracked yet, or one application.
type Row = { key: string; firm: string; app?: Application }
const stageOf = (r: Row): Stage => r.app?.stage ?? 'not-applied'
const collator = new Intl.Collator('en', { sensitivity: 'base' })
const RANK: Record<Stage, number> = {
  offer: 0,
  superday: 1,
  interview: 2,
  'online-test': 3,
  applied: 4,
  rejected: 5,
  'not-applied': 6,
}
const byFirm = (a: Row, b: Row) =>
  collator.compare(a.firm, b.firm) || collator.compare(a.app?.role ?? '', b.app?.role ?? '')
const ORDER: Record<SortId, (a: Row, b: Row) => number> = {
  firm: byFirm,
  stage: (a, b) => RANK[stageOf(a)] - RANK[stageOf(b)] || byFirm(a, b),
  // Soonest first; no date last.
  next: (a, b) => {
    const [x, y] = [a.app?.next ?? 'none', b.app?.next ?? 'none']
    return x < y ? -1 : x > y ? 1 : byFirm(a, b)
  },
  updated: (a, b) => (b.app?.updated ?? -1) - (a.app?.updated ?? -1) || byFirm(a, b),
}

// The status's mark: a ring before applying, Prep Cyan while it's in play, green for an offer,
// grey once rejected.
const DOT: Record<Stage, string> = {
  'not-applied': 'border-[1.5px] border-status',
  applied: 'bg-brand',
  'online-test': 'bg-brand',
  interview: 'bg-brand',
  superday: 'bg-brand',
  offer: 'bg-progress',
  rejected: 'bg-icon-faint',
}

const dayLabel = (date: string) => {
  const [y, m, d] = date.split('-').map(Number)
  return new Date(y, m - 1, d).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    ...(y !== new Date().getFullYear() && { year: 'numeric' }),
  })
}
const nextLabel = (date: string) => {
  const days = daysUntil(date)
  const when =
    days > 1 ? `in ${days} days` : days === 1 ? 'tomorrow' : days === 0 ? 'today' : 'passed'
  return `Next ${dayLabel(date)}, ${when}`
}

function StageSelect({
  value,
  label,
  onChange,
}: {
  value: Stage
  label: string
  onChange: (stage: Stage) => void
}) {
  return (
    <span className="relative shrink-0">
      <span
        aria-hidden="true"
        className={cn(
          'pointer-events-none absolute top-1/2 left-3 size-2 -translate-y-1/2 rounded-full',
          DOT[value],
        )}
      />
      <select
        aria-label={label}
        value={value}
        onChange={(e) => onChange(e.target.value as Stage)}
        className={cn(
          'min-h-9 cursor-pointer appearance-none rounded-full border border-control-border bg-surface py-1.5 pr-8 pl-7 text-[12.5px] font-medium hover:bg-row max-[900px]:min-h-11',
          value === 'not-applied' ? 'text-muted' : 'text-ink-strong',
        )}
      >
        {STAGES.map((s) => (
          <option key={s.id} value={s.id}>
            {s.label}
          </option>
        ))}
      </select>
    </span>
  )
}

function ApplicationRow({ row, onOpen }: { row: Row; onOpen: () => void }) {
  const { app, firm } = row
  const name = app?.role ? `${firm}, ${app.role}` : firm
  const meta = [
    app?.role,
    app?.applied && `Applied ${dayLabel(app.applied)}`,
    app?.next && nextLabel(app.next),
  ].filter(Boolean)
  // Back to Not applied with nothing else written, a listed firm's entry goes: the row is as it was.
  const setStage = (stage: Stage) =>
    app &&
    stage === 'not-applied' &&
    listedFirm(firm) &&
    !(app.role || app.applied || app.next || app.link || app.notes)
      ? removeApplication(app.id)
      : saveApplication(
          app
            ? { ...app, stage }
            : { firm, role: '', stage, applied: null, next: null, link: '', notes: '' },
        )
  return (
    <li className="flex flex-wrap items-start gap-x-3 gap-y-1.5 py-1.5">
      <button
        type="button"
        onClick={onOpen}
        // On phones a row with details takes the full width, its status under it.
        className={cn(
          'min-h-11 flex-[1_1_160px] rounded-lg px-3 py-2 text-left transition-colors hover:bg-row',
          (meta.length > 0 || app?.notes) && 'max-[480px]:basis-full',
        )}
      >
        <span className="sr-only">Details for </span>
        <span className="block text-[14px] font-semibold break-words text-ink-strong">{firm}</span>
        {meta.length > 0 && (
          <span className="mt-0.5 block text-[12.5px] break-words text-muted">
            {meta.join(' · ')}
          </span>
        )}
        {app?.notes && (
          <span className="mt-1 block text-[13px] leading-normal break-words whitespace-pre-wrap text-card-body">
            {app.notes}
          </span>
        )}
      </button>
      <span className="flex items-center gap-1 pt-1 max-[900px]:pt-0 max-[480px]:pl-3">
        {app?.link && (
          <a
            href={app.link}
            target="_blank"
            rel="noopener noreferrer"
            aria-label={`Open the posting for ${name} (new tab)`}
            title="Open the posting"
            className="flex size-11 shrink-0 items-center justify-center rounded-lg text-icon-muted hover:bg-row hover:text-ink-strong"
          >
            <ExternalLink className="size-4" strokeWidth={1.75} aria-hidden="true" />
          </a>
        )}
        <StageSelect value={stageOf(row)} label={`Status, ${name}`} onChange={setStage} />
      </span>
    </li>
  )
}

function Group({
  label,
  rows,
  folded,
  onFold,
  onOpen,
}: {
  label: string
  rows: Row[]
  folded: boolean
  onFold: () => void
  onOpen: (row: Row) => void
}) {
  const list = useId()
  return (
    <section aria-label={label} className="mt-5">
      <h2>
        <button
          type="button"
          aria-expanded={!folded}
          aria-controls={list}
          onClick={onFold}
          className="-ml-1 flex min-h-11 items-center gap-1.5 rounded-lg px-2 text-left hover:bg-row"
        >
          <ChevronDown
            aria-hidden="true"
            className={cn(
              'size-4 shrink-0 text-icon-muted transition-transform motion-reduce:transition-none',
              folded && '-rotate-90',
            )}
            strokeWidth={2}
          />
          <span className="text-[15px] font-semibold tracking-[-0.015em] text-ink-strong">
            {label}
          </span>
          <span className="text-[12.5px] text-muted tabular-nums">{rows.length}</span>
        </button>
      </h2>
      {!folded && (
        <ul id={list} className="mt-1 divide-y divide-card-border">
          {rows.map((row) => (
            <ApplicationRow key={row.key} row={row} onOpen={() => onOpen(row)} />
          ))}
        </ul>
      )}
    </section>
  )
}

export function Applications() {
  const apps = useApplications()
  const { params } = useLocation()
  const shows: { id: Show; label: string }[] = [
    { id: 'all', label: 'All firms' },
    { id: 'mine', label: 'My applications' },
    ...STAGES.filter((s) => s.id !== 'not-applied'),
  ]
  const view: View = {
    show: shows.find((s) => s.id === params.get('show'))?.id ?? 'all',
    sort: SORTS.find((s) => s.id === params.get('sort'))?.id ?? 'firm',
    q: params.get('q') ?? '',
  }
  const setView = (patch: Partial<View>) =>
    navigate(viewUrl({ ...view, ...patch }), { replace: true })
  const [editing, setEditing] = useState<{ app?: Application; firm?: string } | null>(null)
  const [removing, setRemoving] = useState<Application | null>(null)
  // Groups the student opened or folded; until then More banks is folded in All firms.
  const [fold, setFold] = useState<Partial<Record<FirmGroupId, boolean>>>({})
  const { track, fade } = useSegmentFade(view.show)

  // Every listed firm (each application at it, or the firm alone), then the student's own firms.
  const groups: { id: FirmGroupId; label: string; rows: Row[] }[] = [
    ...FIRM_GROUPS.map((g) => ({
      id: g.id,
      label: g.label,
      rows: g.firms.flatMap((firm): Row[] => {
        const at = apps.filter((a) => listedFirm(a.firm)?.name === firm)
        return at.length
          ? at.map((app) => ({ key: app.id, firm: app.firm, app }))
          : [{ key: firm, firm }]
      }),
    })),
    {
      id: 'yours' as const,
      label: 'Your firms',
      rows: apps
        .filter((a) => !listedFirm(a.firm))
        .map((app) => ({ key: app.id, firm: app.firm, app })),
    },
  ]
  const count = (show: Show) =>
    show === 'all'
      ? groups.reduce((n, g) => n + g.rows.length, 0)
      : apps.filter((a) => show === 'mine' || a.stage === show).length
  const query = firmKey(view.q)
  const shown = groups
    .map((g) => ({
      ...g,
      rows: g.rows
        .filter(
          (r) =>
            (view.show === 'all' ||
              (r.app && (view.show === 'mine' || r.app.stage === view.show))) &&
            firmKey(`${r.firm} ${r.app?.role ?? ''}`).includes(query),
        )
        .sort(ORDER[view.sort]),
    }))
    .filter((g) => g.rows.length)
  const folded = (id: FirmGroupId) => fold[id] ?? (id === 'more' && view.show === 'all' && !query)
  const showLabel = shows.find((s) => s.id === view.show)!.label

  return (
    <div className="mx-auto max-w-[1120px] pt-[47px] pb-16">
      <div className="flex flex-wrap items-center justify-between gap-x-6 gap-y-3">
        <h1 className="flex items-center gap-3 text-[28px] leading-9 font-semibold tracking-[-0.035em] text-ink-strong">
          <BriefcaseBusiness className="size-[25px] shrink-0 text-brand" strokeWidth={1.75} />
          Applications
        </h1>
        <button
          type="button"
          onClick={() => setEditing({})}
          className={cn(primaryButton, 'min-h-11 px-4 text-[13.5px]')}
        >
          <Plus className="size-4" strokeWidth={2} aria-hidden="true" />
          Add application
        </button>
      </div>
      <p className="mt-2 max-w-[640px] text-[13.5px] leading-normal text-card-body">
        Set each firm’s status as you apply, and add any firm that isn’t listed. Open a row for its
        role, dates, posting and notes. Saved in this browser.
      </p>

      {/* How many are at each stage, and which are shown. Phones get a select instead. */}
      <div className="mt-6">
        <label className="mobile-topic-picker">
          Show
          <select value={view.show} onChange={(e) => setView({ show: e.target.value as Show })}>
            {shows.map((s) => (
              <option key={s.id} value={s.id}>
                {s.label} ({count(s.id)})
              </option>
            ))}
          </select>
        </label>
        <div
          ref={track}
          role="tablist"
          aria-label="Show"
          {...rovingTabs}
          className={segmentTrack}
          style={fade}
        >
          {shows.map((s) => {
            const on = view.show === s.id
            const n = count(s.id)
            return (
              <button
                key={s.id}
                type="button"
                role="tab"
                aria-selected={on}
                tabIndex={on ? 0 : -1}
                onClick={() => setView({ show: s.id })}
                className={segmentTab(on, n === 0)}
              >
                {s.label}
                <span className={cn('text-[12px] tabular-nums', on ? 'text-brand' : 'text-muted')}>
                  {n}
                </span>
              </button>
            )
          })}
        </div>
      </div>

      <div className="mt-4 flex flex-wrap items-center gap-3">
        <ListSearch
          value={view.q}
          onChange={(q) => setView({ q })}
          label="Search firms and roles"
        />
        <label className="flex items-center gap-2 text-[12.5px] text-muted">
          Sort
          <select
            value={view.sort}
            onChange={(e) => setView({ sort: e.target.value as SortId })}
            className="min-h-[38px] cursor-pointer appearance-none rounded-lg border border-control-border bg-surface py-1.5 pr-9 pl-3 text-[13px] font-medium text-ink-strong hover:bg-row max-[900px]:min-h-11"
          >
            {SORTS.map((s) => (
              <option key={s.id} value={s.id}>
                {s.label}
              </option>
            ))}
          </select>
        </label>
      </div>

      {shown.length ? (
        shown.map((g) => (
          <Group
            key={g.id}
            label={g.label}
            rows={g.rows}
            folded={folded(g.id)}
            onFold={() => setFold((f) => ({ ...f, [g.id]: !folded(g.id) }))}
            onOpen={(row) => setEditing(row.app ? { app: row.app } : { firm: row.firm })}
          />
        ))
      ) : (
        <div className="mx-auto mt-12 max-w-md text-center">
          <h2 className="text-[15px] font-semibold text-ink-strong">
            {view.q.trim()
              ? `Nothing matches “${view.q.trim()}”`
              : view.show === 'mine'
                ? 'No applications yet'
                : `None at ${showLabel} yet`}
          </h2>
          <p className="mt-1.5 text-[13px] leading-normal text-card-body">
            {view.show === 'mine' && !view.q.trim()
              ? 'Set a firm’s status in All firms as you apply, or add a firm that isn’t listed.'
              : 'Try another search, or see every firm.'}
          </p>
          <button
            type="button"
            onClick={() => setView({ show: 'all', q: '' })}
            className={cn(quietButton, 'mx-auto mt-3 min-h-11 px-4 text-[13.5px] font-medium')}
          >
            Show all firms
          </button>
        </div>
      )}

      {editing && (
        <ApplicationDialog
          {...editing}
          onClose={() => setEditing(null)}
          onRemove={() => {
            setRemoving(editing.app ?? null)
            setEditing(null)
          }}
        />
      )}
      {removing && (
        <Confirm
          title={`Remove ${removing.firm}?`}
          action="Remove"
          onConfirm={() => removeApplication(removing.id)}
          onClose={() => setRemoving(null)}
        >
          Its status, dates, link and notes are deleted from this browser.
          {listedFirm(removing.firm) ? ' The firm stays listed, as Not applied.' : ''}
        </Confirm>
      )}
    </div>
  )
}
