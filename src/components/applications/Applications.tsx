import { BriefcaseBusiness, ChevronDown, ExternalLink, Plus } from 'lucide-react'
import { useState } from 'react'
import { ApplicationDialog } from './ApplicationDialog'
import { Confirm } from '@/components/report/ProgressMenu'
import { ListSearch } from '@/components/shared/ListSearch'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import {
  COVER_LETTER,
  openStatus,
  placesOf,
  PROGRAMS,
  blankApplication,
  removeApplication,
  saveApplication,
  STAGES,
  useApplications,
  type Application,
  type CoverLetter,
  type OpenStatus,
  type ProgramId,
  type Stage,
} from '@/data/applications'
import { FIRM_GROUPS, firmKey, listedFirm, type FirmGroupId } from '@/data/firms'
import { useIndicator } from '@/lib/motion'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn, rovingTabs, viewTab } from '@/lib/utils'

// The application tracker, one tab per recruiting program: a table of every listed bank, grouped
// Bulge Bracket, Elite Boutique, Middle Market, then More banks (folded until opened) and the
// firms the student added. Each row is a firm (or one application at it in this program) with the
// student's status, set right there, and what they've noted: the program and its posting, when it
// opens and closes (the closing day green while it's open), the latest stage, locations and last
// year's opening. A cell they haven't filled stays empty; the company opens the rest. The program,
// search and filters are in the URL (/applications?program=sa-2028&status=applied&q=lazard).

const OPEN: { id: OpenStatus; label: string }[] = [
  { id: 'open', label: 'Open' },
  { id: 'upcoming', label: 'Not open yet' },
  { id: 'closed', label: 'Closed' },
  { id: 'unknown', label: 'No opening date' },
]
type View = {
  program: ProgramId
  q: string
  status: Stage | ''
  open: OpenStatus | ''
  loc: string
  cover: CoverLetter
}

const viewUrl = ({ program, q, status, open, loc, cover }: View) => {
  const params = new URLSearchParams({
    ...(program !== PROGRAMS[0].id && { program }),
    ...(status && { status }),
    ...(open && { open }),
    ...(loc && { loc }),
    ...(cover && { cover }),
    ...(q && { q }),
  })
  return `${PAGE_PATH.applications}${params.size ? `?${params}` : ''}`
}

// A row: a listed firm not tracked in this program yet, or one application.
type Row = { key: string; firm: string; app?: Application }
const collator = new Intl.Collator('en', { sensitivity: 'base' })
const byFirm = (a: Row, b: Row) =>
  collator.compare(a.firm, b.firm) || collator.compare(a.app?.role ?? '', b.app?.role ?? '')

// The status's mark and text: a ring before applying, Prep Cyan while it's in play, green for an
// offer, grey once rejected.
const DOT: Record<Stage, string> = {
  'not-applied': 'border-[1.5px] border-status',
  applied: 'bg-brand',
  'online-test': 'bg-brand',
  interview: 'bg-brand',
  superday: 'bg-brand',
  offer: 'bg-progress',
  rejected: 'bg-icon-faint',
}
const TEXT: Record<Stage, string> = {
  'not-applied': 'text-muted',
  applied: 'text-brand',
  'online-test': 'text-brand',
  interview: 'text-brand',
  superday: 'text-brand',
  offer: 'text-progress',
  rejected: 'text-muted',
}

// "23 Oct 26": one width for every date, so the date columns line up.
const dayLabel = (date: string) => {
  const [y, m, d] = date.split('-').map(Number)
  return new Date(y, m - 1, d).toLocaleDateString('en-GB', {
    day: '2-digit',
    month: 'short',
    year: '2-digit',
  })
}

// Column headings, with widths the dates and short fields keep while Program takes what's left.
const COLUMNS = [
  ['My status', 'w-[148px] text-left'],
  ['Company', 'w-[170px]'],
  ['Program', ''],
  ['Opens', 'w-[92px]'],
  ['Closes', 'w-[92px]'],
  ['Latest stage', 'w-[116px]'],
  ['Locations', 'w-[116px]'],
  ['Last year opened', 'w-[132px]'],
] as const

// A table cell: hairline rules between cells, like a spreadsheet; text centered.
const cell = 'border-t border-l border-card-border px-3 py-1.5 text-center break-words'

function ApplicationRow({
  row,
  program,
  onOpen,
}: {
  row: Row
  program: ProgramId
  onOpen: () => void
}) {
  const { app, firm } = row
  const name = app?.role ? `${firm}, ${app.role}` : firm
  const stage = app?.stage ?? 'not-applied'
  // Back to Not applied with nothing else written, a listed firm's entry goes: the row is as it was.
  const setStage = (stage: Stage) => {
    if (app && stage === 'not-applied' && listedFirm(firm)) {
      const { id: _id, firm: _firm, program: _program, stage: _stage, updated: _at, ...rest } = app
      if (!Object.values(rest).some(Boolean)) return removeApplication(app.id)
    }
    saveApplication(app ? { ...app, stage } : { ...blankApplication(firm, program), stage })
  }
  const open = app && openStatus(app)
  return (
    <tr className="group/row text-card-body">
      <td className="relative border-t border-card-border p-0">
        <span
          aria-hidden="true"
          className={cn(
            'pointer-events-none absolute top-1/2 left-3 size-2 -translate-y-1/2 rounded-full',
            DOT[stage],
          )}
        />
        <select
          aria-label={`My status, ${name}`}
          value={stage}
          onChange={(e) => setStage(e.target.value as Stage)}
          className={cn(
            'min-h-9 w-full cursor-pointer appearance-none bg-transparent py-1.5 pr-8 pl-7 text-[13px] font-medium group-hover/row:bg-row/60 hover:bg-row',
            TEXT[stage],
          )}
        >
          {STAGES.map((s) => (
            <option key={s.id} value={s.id}>
              {s.label}
            </option>
          ))}
        </select>
      </td>
      <th scope="row" className={cn(cell, 'p-0 font-normal group-hover/row:bg-row/60')}>
        <button
          type="button"
          onClick={onOpen}
          className="min-h-9 w-full px-3 py-1.5 text-[13.5px] font-medium text-ink-strong hover:text-brand hover:underline"
        >
          <span className="sr-only">Details for </span>
          {firm}
        </button>
      </th>
      <td className={cn(cell, 'group-hover/row:bg-row/60')}>
        {app?.link ? (
          <a
            href={app.link}
            target="_blank"
            rel="noopener noreferrer"
            className="rounded text-brand hover:underline"
          >
            {app.role || 'Posting'}
            <ExternalLink
              className="ml-1 inline size-3.5 align-[-2px]"
              strokeWidth={1.75}
              aria-hidden="true"
            />
            <span className="sr-only">(opens in a new tab)</span>
          </a>
        ) : (
          <span className="text-ink-strong">{app?.role}</span>
        )}
      </td>
      {/* The opening day is green once open and cyan while it's still to come; the closing day is
          green while open. */}
      <td
        className={cn(
          cell,
          'tabular-nums',
          app?.opens && open === 'open' && 'bg-progress-soft font-medium text-progress',
          app?.opens && open === 'upcoming' && 'bg-brand-soft font-medium text-brand',
          !(app?.opens && (open === 'open' || open === 'upcoming')) && 'group-hover/row:bg-row/60',
        )}
      >
        {app?.opens && dayLabel(app.opens)}
        {app?.opens && open === 'upcoming' && <span className="sr-only"> (not open yet)</span>}
      </td>
      <td
        className={cn(
          cell,
          'tabular-nums',
          app?.closes && open === 'open'
            ? 'bg-progress-soft font-medium text-progress'
            : 'group-hover/row:bg-row/60',
          open === 'closed' && 'text-muted',
        )}
      >
        {app?.closes && dayLabel(app.closes)}
        {app?.closes && open === 'open' && <span className="sr-only"> (open now)</span>}
      </td>
      <td className={cn(cell, 'group-hover/row:bg-row/60')}>{app?.latest}</td>
      <td className={cn(cell, 'group-hover/row:bg-row/60')}>{app?.locations}</td>
      <td className={cn(cell, 'tabular-nums group-hover/row:bg-row/60')}>
        {app?.lastYear && dayLabel(app.lastYear)}
      </td>
    </tr>
  )
}

// A filter: its name inside the control, then what's chosen; outlined in cyan while it narrows the
// table.
function Filter<T extends string>({
  label,
  value,
  any,
  options,
  onChange,
}: {
  label: string
  value: T | ''
  any: string
  options: readonly { id: T; label: string }[]
  onChange: (value: T | '') => void
}) {
  return (
    <label
      className={cn(
        'flex min-h-[38px] items-center rounded-lg border pl-3 text-[13px] whitespace-nowrap max-[900px]:min-h-11',
        value ? 'border-brand bg-brand-soft' : 'border-control-border bg-surface hover:bg-row',
      )}
    >
      <span className="text-muted">{label}</span>
      <select
        value={value}
        onChange={(e) => onChange(e.target.value as T | '')}
        className={cn(
          'min-w-0 cursor-pointer appearance-none self-stretch rounded-lg bg-transparent py-1.5 pr-8 pl-1.5 font-medium',
          value ? 'text-brand' : 'text-ink-strong',
        )}
      >
        <option value="">{any}</option>
        {options.map((o) => (
          <option key={o.id} value={o.id}>
            {o.label}
          </option>
        ))}
      </select>
    </label>
  )
}

export function Applications() {
  const apps = useApplications()
  const { params } = useLocation()
  const view: View = {
    program: PROGRAMS.find((p) => p.id === params.get('program'))?.id ?? PROGRAMS[0].id,
    q: params.get('q') ?? '',
    status: STAGES.find((s) => s.id === params.get('status'))?.id ?? '',
    open: OPEN.find((o) => o.id === params.get('open'))?.id ?? '',
    loc: params.get('loc') ?? '',
    cover: COVER_LETTER.find((c) => c.id === params.get('cover'))?.id ?? '',
  }
  const setView = (patch: Partial<View>) =>
    navigate(viewUrl({ ...view, ...patch }), { replace: true })
  const [editing, setEditing] = useState<{
    app?: Application
    firm?: string
  } | null>(null)
  const [removing, setRemoving] = useState<Application | null>(null)
  // Groups the student opened or folded; until then More banks is folded unless filtering.
  const [fold, setFold] = useState<Partial<Record<FirmGroupId, boolean>>>({})
  const tabs = useIndicator<HTMLDivElement>(view.program)

  const inProgram = apps.filter((a) => a.program === view.program)
  // Every listed firm (each application at it in this program, or the firm alone), then the
  // student's own firms.
  const groups: { id: FirmGroupId; label: string; rows: Row[] }[] = [
    ...FIRM_GROUPS.map((g) => ({
      id: g.id,
      label: g.label,
      rows: g.firms.flatMap((firm): Row[] => {
        const at = inProgram.filter((a) => listedFirm(a.firm)?.name === firm)
        return at.length
          ? at.map((app) => ({ key: app.id, firm: app.firm, app }))
          : [{ key: firm, firm }]
      }),
    })),
    {
      id: 'yours' as const,
      label: 'Your firms',
      rows: inProgram
        .filter((a) => !listedFirm(a.firm))
        .map((app) => ({ key: app.id, firm: app.firm, app })),
    },
  ]

  // The places the student has written in this program, once each, A to Z (and the one in the
  // address, so the filter shows it even when nothing there has it any more).
  const places = new Map<string, string>()
  for (const p of [...inProgram.flatMap((a) => placesOf(a.locations)), view.loc].filter(Boolean))
    if (!places.has(p.toLowerCase())) places.set(p.toLowerCase(), p)
  const locations = [...places.values()].sort(collator.compare).map((p) => ({ id: p, label: p }))

  const query = firmKey(view.q)
  const loc = view.loc.toLowerCase()
  const matches = ({ firm, app }: Row) =>
    (!view.status || (app?.stage ?? 'not-applied') === view.status) &&
    (!view.open || (app ? openStatus(app) : 'unknown') === view.open) &&
    (!loc || (!!app && placesOf(app.locations).some((p) => p.toLowerCase() === loc))) &&
    (!view.cover || app?.coverLetter === view.cover) &&
    firmKey(`${firm} ${app?.role ?? ''} ${app?.locations ?? ''}`).includes(query)
  const shown = groups
    .map((g) => ({ ...g, rows: g.rows.filter(matches).sort(byFirm) }))
    .filter((g) => g.rows.length)
  const filtering = !!(view.status || view.open || view.loc || view.cover || query)
  const folded = (id: FirmGroupId) => fold[id] ?? (id === 'more' && !filtering)
  const program = PROGRAMS.find((p) => p.id === view.program)!

  return (
    // A container, so the tabs, filters and table fit the room the page has (beside an open sidebar
    // or not), not the window.
    <div className="@container mx-auto max-w-[1120px] pt-[47px] pb-16">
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
      <p className="mt-1 text-[13.5px] text-card-body">
        Set your status at each firm. Open a company to add its program, dates and locations; saved
        in this browser.
      </p>

      {/* The programs: underline tabs, a select where the five don't fit on one line. */}
      <div className="mt-4">
        <label className="hidden items-center gap-2.5 text-[13px] text-muted @max-[820px]:flex">
          Program
          <select
            className="min-h-11 min-w-0 flex-1 rounded-lg border border-control-border bg-surface py-2 pr-8 pl-3 text-[14px] text-ink"
            value={view.program}
            onChange={(e) => setView({ program: e.target.value as ProgramId })}
          >
            {PROGRAMS.map((p) => (
              <option key={p.id} value={p.id}>
                {p.label}
              </option>
            ))}
          </select>
        </label>
        <div
          ref={tabs}
          role="tablist"
          aria-label="Program"
          {...rovingTabs}
          className="slide-indicator slide-underline flex gap-x-6 border-b border-card-border @max-[820px]:hidden"
        >
          {PROGRAMS.map((p) => {
            const on = view.program === p.id
            return (
              <button
                key={p.id}
                type="button"
                role="tab"
                aria-selected={on}
                tabIndex={on ? 0 : -1}
                onClick={() => setView({ program: p.id })}
                className={viewTab(on)}
              >
                {p.label}
              </button>
            )
          })}
        </div>
      </div>

      <div className="mt-4 flex flex-wrap items-center gap-2">
        <div className="w-[240px] max-w-full [&>label]:w-full">
          <ListSearch
            value={view.q}
            onChange={(q) => setView({ q })}
            label="Search firms and programs"
          />
        </div>
        <Filter
          label="My status"
          any="Any"
          value={view.status}
          options={STAGES}
          onChange={(status) => setView({ status })}
        />
        <Filter
          label="Open status"
          any="Any"
          value={view.open}
          options={OPEN}
          onChange={(open) => setView({ open })}
        />
        <Filter
          label="Location"
          any="Any"
          value={view.loc}
          options={locations}
          onChange={(loc) => setView({ loc })}
        />
        <Filter
          label="Cover letter"
          any="Any"
          value={view.cover}
          options={COVER_LETTER}
          onChange={(cover) => setView({ cover })}
        />
        {filtering && (
          <button
            type="button"
            onClick={() => setView({ q: '', status: '', open: '', loc: '', cover: '' })}
            className="min-h-[38px] rounded-lg px-2.5 text-[13px] font-medium text-brand hover:bg-row max-[900px]:min-h-11"
          >
            Clear filters
          </button>
        )}
      </div>

      {shown.length ? (
        // Wide enough, the column headings stay in view as the page scrolls; narrower, the table
        // scrolls sideways inside its frame, never the page.
        <div className="mt-3 overflow-x-auto rounded-xl border border-card-border bg-surface @min-[1040px]:overflow-visible">
          <table className="w-full min-w-[1040px] border-separate border-spacing-0 text-[13px]">
            <caption className="sr-only">{program.label}</caption>
            <thead>
              <tr>
                {COLUMNS.map(([c, width], i) => (
                  <th
                    key={c}
                    scope="col"
                    className={cn(
                      'sticky top-0 z-10 bg-ink-strong px-3 py-2.5 text-center text-[12.5px] font-semibold whitespace-nowrap text-on-ink',
                      width,
                      i === 0 && 'rounded-tl-[11px] pl-7',
                      i === COLUMNS.length - 1 && 'rounded-tr-[11px]',
                    )}
                  >
                    {c}
                  </th>
                ))}
              </tr>
            </thead>
            {shown.map((g) => (
              <tbody key={g.id}>
                <tr>
                  <th
                    colSpan={COLUMNS.length}
                    scope="rowgroup"
                    className="border-t border-card-border bg-tab p-0 text-left font-normal"
                  >
                    <button
                      type="button"
                      aria-expanded={!folded(g.id)}
                      onClick={() => setFold((f) => ({ ...f, [g.id]: !folded(g.id) }))}
                      className="flex min-h-9 w-full items-center gap-2 px-3 text-left hover:bg-row"
                    >
                      <ChevronDown
                        aria-hidden="true"
                        className={cn(
                          'size-4 shrink-0 text-icon-muted transition-transform motion-reduce:transition-none',
                          folded(g.id) && '-rotate-90',
                        )}
                        strokeWidth={2}
                      />
                      <span className="text-[13.5px] font-semibold text-ink-strong">{g.label}</span>
                      <span className="text-[12px] text-muted tabular-nums">{g.rows.length}</span>
                    </button>
                  </th>
                </tr>
                {!folded(g.id) &&
                  g.rows.map((row) => (
                    <ApplicationRow
                      key={row.key}
                      row={row}
                      program={view.program}
                      onOpen={() => setEditing(row.app ? { app: row.app } : { firm: row.firm })}
                    />
                  ))}
              </tbody>
            ))}
          </table>
        </div>
      ) : (
        <div className="mx-auto mt-12 max-w-md text-center">
          <h2 className="text-[15px] font-semibold text-ink-strong">
            {view.q.trim()
              ? `Nothing matches “${view.q.trim()}”`
              : `Nothing in ${program.label} matches these filters`}
          </h2>
          <p className="mt-1.5 text-[13px] leading-normal text-card-body">
            Dates, locations and cover letters show once you add them to a firm.
          </p>
          <button
            type="button"
            onClick={() => setView({ q: '', status: '', open: '', loc: '', cover: '' })}
            className={cn(quietButton, 'mx-auto mt-3 min-h-11 px-4 text-[13.5px] font-medium')}
          >
            Clear filters
          </button>
        </div>
      )}

      {editing && (
        <ApplicationDialog
          {...editing}
          program={view.program}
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
