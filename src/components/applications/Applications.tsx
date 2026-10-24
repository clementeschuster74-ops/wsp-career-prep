import { ExternalLink, Minus, Plus } from 'lucide-react'
import { useState } from 'react'
import { ApplicationDialog } from './ApplicationDialog'
import { filterControl, filterLabel, Filter, MultiFilter } from './Filters'
import { StatusMenu } from './StatusMenu'
import { Confirm } from '@/components/report/ProgressMenu'
import { primaryButton, quietButton } from '@/components/shared/buttons'
import {
  COVER_LETTER,
  dayLabel,
  openStatus,
  placesOf,
  PROGRAMS,
  RECENT_DAYS,
  recentlyOpened,
  blankApplication,
  removeApplication,
  saveApplication,
  STAGES,
  useApplications,
  type Application,
  type CoverLetter,
  type ProgramId,
  type Stage,
} from '@/data/applications'
import { FIRM_GROUPS, firmKey, listedFirm, type FirmGroupId } from '@/data/firms'
import { talkedTo, useFirmContacts, type FirmContact } from '@/data/networking'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn, rovingTabs } from '@/lib/utils'

// The application tracker, one tab per recruiting program: a table of every listed bank, grouped
// Bulge Bracket, Elite Boutique, Middle Market, then More banks (folded until opened) and the
// firms the student added. Each row is a firm (or one application at it in this program) with the
// student's status, set right there, and what they've noted: the program and its posting, when it
// opens and closes (the closing day green while it's open), the latest stage, locations and last
// year's opening. A cell they haven't filled stays empty; the company opens the rest. The program,
// search and filters are in the URL (/applications?program=sa-2028&status=applied&q=lazard).

const OPEN = [
  { id: 'open', label: 'Open programs only' },
  { id: 'recent', label: 'Recently opened only' },
] as const
type OpenFilter = (typeof OPEN)[number]['id']
type View = {
  program: ProgramId
  q: string
  status: Stage[]
  open: OpenFilter | ''
  loc: string[]
  cover: CoverLetter
}

// Several statuses or places go in the address comma-separated (a place never holds a comma).
const viewUrl = ({ program, q, status, open, loc, cover }: View) => {
  const params = new URLSearchParams({
    ...(program !== PROGRAMS[0].id && { program }),
    ...(status.length && { status: status.join(',') }),
    ...(open && { open }),
    ...(loc.length && { loc: loc.join(',') }),
    ...(cover && { cover }),
    ...(q && { q }),
  })
  return `${PAGE_PATH.applications}${params.size ? `?${params}` : ''}`
}

// A row: a listed firm not tracked in this program yet, or one application.
type Row = { key: string; firm: string; app?: Application }
const collator = new Intl.Collator('en', { sensitivity: 'base' })
const list = (param: string | null) => (param ? param.split(',').filter(Boolean) : [])
const byFirm = (a: Row, b: Row) =>
  collator.compare(a.firm, b.firm) || collator.compare(a.app?.role ?? '', b.app?.role ?? '')

// Column headings. Contacts, Materials and Notes show only once something in the table fills
// them, so an empty column never takes room.
const COLUMNS = [
  'My status',
  'Company name',
  'Contacts',
  'Program name',
  'Opening date',
  'Closing date',
  'Latest stage',
  'Locations',
  'Last year opening',
  'Materials',
  'Notes',
] as const
type Extras = { contacts: boolean; materials: boolean; notes: boolean }
const EXTRA = { Contacts: 'contacts', Materials: 'materials', Notes: 'notes' } as const

// A table cell: hairline rules between cells, like a spreadsheet; text centered.
const cell = 'border-t border-l border-card-border px-3 py-0.5 text-center whitespace-nowrap'
// Text columns (program, latest stage, locations) wrap only when the table runs out of room.
const text = cn(cell, 'min-w-[100px] whitespace-normal')
// Date cells: green while open, blue when it opened in the last week (bold, it's news).
const fill = {
  open: 'bg-date-open text-on-date-open',
  recent: 'bg-date-soon font-semibold text-on-date-soon',
}

function ApplicationRow({
  row,
  program,
  people,
  extras,
  onOpen,
}: {
  row: Row
  program: ProgramId
  extras: Extras
  // Who the student has been in touch with at this firm, from Networking.
  people: FirmContact[]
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
  const recent = !!app && recentlyOpened(app)
  const places = placesOf(app?.locations ?? '')
  return (
    // Each row paints its own background so the pinned status cell can take it (bg-inherit).
    <tr className="bg-surface text-[14px] text-ink-strong even:bg-row hover:bg-brand-soft">
      {/* Pinned left; raised over the rows below while its menu is open. */}
      <td className="sticky left-0 z-[5] border-t border-r border-card-border bg-inherit p-0 has-[[aria-expanded=true]]:z-[15]">
        <StatusMenu value={stage} label={`My status, ${name}`} onChange={setStage} />
      </td>
      <th scope="row" className={cn(cell, 'p-0 font-normal')}>
        <button
          type="button"
          onClick={onOpen}
          className="min-h-7 w-full px-2 py-0.5 text-brand hover:underline focus-visible:outline-offset-[-3px]!"
        >
          <span className="sr-only">Details for </span>
          {firm}
        </button>
      </th>
      {/* Who they've talked to there, from Networking. */}
      {extras.contacts && (
        <td className={text}>
          {people
            .filter(talkedTo)
            .map((p) => p.name)
            .join(', ')}
        </td>
      )}
      <td className={cn(text, 'min-w-[170px]')}>
        {app?.link ? (
          <a
            href={app.link}
            target="_blank"
            rel="noopener noreferrer"
            className="rounded text-brand underline-offset-2 hover:underline"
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
          app?.role
        )}
      </td>
      <td
        className={cn(
          cell,
          'whitespace-nowrap tabular-nums',
          open === 'open' && (recent ? fill.recent : fill.open),
        )}
      >
        {app?.opens && dayLabel(app.opens)}
        {open === 'open' && (
          <span className="sr-only">{recent ? ' (recently opened)' : ' (open now)'}</span>
        )}
      </td>
      <td
        className={cn(
          cell,
          'whitespace-nowrap tabular-nums',
          app?.closes && open === 'open' && fill.open,
          open === 'closed' && 'text-muted',
        )}
      >
        {app?.closes && dayLabel(app.closes)}
        {app?.closes && open === 'open' && <span className="sr-only"> (open now)</span>}
      </td>
      <td className={text}>{app?.latest}</td>
      {/* One place by name; several as a count, listed on hover and to screen readers. */}
      <td className={text} title={places.length > 1 ? places.join(', ') : undefined}>
        {places.length > 1 ? (
          <>
            <span aria-hidden="true">{places.length} locations</span>
            <span className="sr-only">{places.join(', ')}</span>
          </>
        ) : (
          places[0]
        )}
      </td>
      <td className={cn(cell, 'whitespace-nowrap tabular-nums')}>
        {app?.lastYear && dayLabel(app.lastYear)}
      </td>
      {/* What to send beyond a resume: CL when a cover letter is required. */}
      {extras.materials && (
        <td className={cell}>
          {app?.coverLetter === 'required' && (
            <abbr title="Cover letter required" className="no-underline">
              CL
            </abbr>
          )}
        </td>
      )}
      {/* The notes' first line; the details hold the rest. */}
      {extras.notes && (
        <td className={cn(text, 'min-w-[240px] text-left')}>{app?.notes.split('\n')[0]}</td>
      )}
    </tr>
  )
}

export function Applications() {
  const apps = useApplications()
  const contacts = useFirmContacts()
  const { params } = useLocation()
  const view: View = {
    program: PROGRAMS.find((p) => p.id === params.get('program'))?.id ?? PROGRAMS[0].id,
    q: params.get('q') ?? '',
    status: STAGES.map((s) => s.id).filter((id) => list(params.get('status')).includes(id)),
    open: OPEN.find((o) => o.id === params.get('open'))?.id ?? '',
    loc: list(params.get('loc')),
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

  const inProgram = apps.filter((a) => a.program === view.program)
  // Every listed firm (each application at it in this program, or the firm alone), then the
  // student's own firms.
  const groups: { id: FirmGroupId; label: string; rows: Row[] }[] = [
    ...FIRM_GROUPS.map((g) => ({
      id: g.id,
      label: g.label,
      rows: g.firms.flatMap((firm): Row[] => {
        const at = inProgram.filter((a) => listedFirm(a.firm)?.name === firm)
        // Keyed by the firm and place, so the row (and focus on its status) stays put when its
        // first status is set.
        return at.length
          ? at.map((app, i) => ({ key: `${firm}-${i}`, firm: app.firm, app }))
          : [{ key: `${firm}-0`, firm }]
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
  for (const p of [...inProgram.flatMap((a) => placesOf(a.locations)), ...view.loc])
    if (!places.has(p.toLowerCase())) places.set(p.toLowerCase(), p)
  const locations = [...places.values()].sort(collator.compare).map((p) => ({ id: p, label: p }))

  const query = firmKey(view.q)
  const loc = view.loc.map((p) => p.toLowerCase())
  const matches = ({ firm, app }: Row) =>
    (!view.status.length || view.status.includes(app?.stage ?? 'not-applied')) &&
    (!view.open ||
      (!!app && (view.open === 'recent' ? recentlyOpened(app) : openStatus(app) === 'open'))) &&
    (!loc.length ||
      (!!app && placesOf(app.locations).some((p) => loc.includes(p.toLowerCase())))) &&
    (!view.cover || app?.coverLetter === view.cover) &&
    firmKey(`${firm} ${app?.role ?? ''} ${app?.locations ?? ''}`).includes(query)
  const shown = groups
    .map((g) => ({ ...g, rows: g.rows.filter(matches).sort(byFirm) }))
    .filter((g) => g.rows.length)
  const filtering = !!(view.status.length || view.open || view.loc.length || view.cover || query)
  const folded = (id: FirmGroupId) => fold[id] ?? (id === 'more' && !filtering)
  const rows = shown.flatMap((g) => g.rows)
  const extras: Extras = {
    contacts: rows.some((r) => contacts.get(firmKey(r.firm))?.some(talkedTo)),
    materials: rows.some((r) => r.app?.coverLetter === 'required'),
    notes: rows.some((r) => r.app?.notes.trim()),
  }
  const columns = COLUMNS.filter((c) => !(c in EXTRA) || extras[EXTRA[c as keyof typeof EXTRA]])
  const program = PROGRAMS.find((p) => p.id === view.program)!

  return (
    // A container, so the tabs, filters and table fit the room the page has (beside an open sidebar
    // or not), not the window.
    // On desktop the page fits the window and only the table scrolls, so there is one scroll, not
    // two; on phones the page scrolls as usual.
    <div className="page-wide @container mx-auto flex flex-col pt-6 pb-4 min-[901px]:h-dvh">
      <h1 className="page-display text-center text-[32px] leading-10 font-semibold tracking-[-0.035em] text-ink-strong">
        Applications Tracker
      </h1>
      <p className="mt-0.5 text-center text-[13.5px] text-card-body">
        Set your status at each firm. Open a company to add its program, dates and locations; saved
        in this browser.
      </p>

      {/* The programs: pill tabs, the open one standing out. */}
      <div className="mt-3">
        <div
          role="tablist"
          aria-label="Program"
          {...rovingTabs}
          className="flex flex-wrap justify-center gap-2"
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
                className={cn(
                  'min-h-8 rounded-full px-5 text-[13px] font-medium whitespace-nowrap transition-colors motion-reduce:transition-none',
                  on
                    ? 'bg-pill-on text-on-pill-on'
                    : 'bg-pill text-on-pill hover:bg-pill-on hover:text-on-pill-on',
                )}
              >
                {p.label}
              </button>
            )
          })}
        </div>
      </div>

      {/* Search and filters, each named above it, then Add application. */}
      <div className="mt-3 flex flex-wrap items-end justify-center gap-x-4 gap-y-2">
        <label className={filterLabel}>
          Search
          <input
            type="search"
            value={view.q}
            onChange={(e) => setView({ q: e.target.value })}
            onKeyDown={(e) => e.key === 'Escape' && setView({ q: '' })}
            placeholder="Firm or program"
            className={cn(filterControl, 'px-2.5 placeholder:text-placeholder')}
          />
        </label>
        <MultiFilter
          label="My status"
          value={view.status}
          options={STAGES}
          // In stage order, whatever order they were ticked in.
          onChange={(status) =>
            setView({ status: STAGES.map((s) => s.id).filter((id) => status.includes(id)) })
          }
        />
        <Filter
          label="Open status"
          value={view.open}
          options={OPEN}
          onChange={(open) => setView({ open })}
        />
        <MultiFilter
          label="Location"
          value={view.loc}
          options={locations}
          empty="Locations you add to a firm show here"
          onChange={(loc) => setView({ loc })}
        />
        <Filter
          label="Cover letter"
          value={view.cover}
          options={COVER_LETTER}
          onChange={(cover) => setView({ cover })}
        />
        {filtering && (
          <button
            type="button"
            onClick={() => setView({ q: '', status: [], open: '', loc: [], cover: '' })}
            className="min-h-8 rounded-md px-2 text-[14px] font-medium text-brand hover:underline"
          >
            Clear filters
          </button>
        )}
        <button
          type="button"
          onClick={() => setEditing({})}
          className={cn(primaryButton, 'min-h-8 px-4 text-[13.5px]')}
        >
          <Plus className="size-4" strokeWidth={2} aria-hidden="true" />
          Add application
        </button>
      </div>

      {/* What the date colors mean. */}
      <p className="mt-3 flex flex-wrap items-center justify-center gap-x-5 gap-y-1 text-[13px] text-card-body">
        <span className="flex items-center gap-1.5">
          <span aria-hidden="true" className="size-3 rounded-[3px] bg-date-open" />
          Open
        </span>
        <span className="flex items-center gap-1.5">
          <span aria-hidden="true" className="size-3 rounded-[3px] bg-date-soon" />
          Opened in the last {RECENT_DAYS} days
        </span>
      </p>

      {shown.length ? (
        // A spreadsheet: one line per row, the table scrolling inside its frame (both ways) with
        // the column headings and the tier band pinned at its top.
        <div className="relative mt-2 min-h-[240px] flex-1 overflow-auto rounded-lg border border-card-border max-[900px]:max-h-[calc(100dvh-64px)]">
          <table className="w-full border-separate border-spacing-0 bg-surface">
            <caption className="sr-only">{program.label}</caption>
            <thead>
              <tr>
                {columns.map((c, i) => (
                  <th
                    key={c}
                    scope="col"
                    className={cn(
                      'sticky top-0 z-20 h-8 bg-grid-head px-3 text-center text-[14px] font-bold whitespace-nowrap text-on-grid',
                      i === 0 && 'left-0 z-30 w-[200px] min-w-[200px]',
                      i === 0 && 'rounded-tl-lg',
                      i === columns.length - 1 && 'rounded-tr-lg',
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
                    colSpan={columns.length}
                    scope="rowgroup"
                    className="sticky top-8 z-10 bg-grid-band p-0 text-left font-normal"
                  >
                    <button
                      type="button"
                      aria-expanded={!folded(g.id)}
                      onClick={() => setFold((f) => ({ ...f, [g.id]: !folded(g.id) }))}
                      className="flex min-h-6 w-full items-center text-left text-[14px] text-on-grid hover:bg-grid-head focus-visible:outline-offset-[-3px]!"
                    >
                      {/* Pinned left, so the label stays in view as the table scrolls sideways. */}
                      <span className="sticky left-3 flex items-center gap-2">
                        {folded(g.id) ? (
                          <Plus aria-hidden="true" className="size-3.5 shrink-0" strokeWidth={3} />
                        ) : (
                          <Minus aria-hidden="true" className="size-3.5 shrink-0" strokeWidth={3} />
                        )}
                        {g.label}
                        <span className="text-[12px] text-on-grid/70 tabular-nums">
                          {g.rows.length}
                        </span>
                      </span>
                    </button>
                  </th>
                </tr>
                {!folded(g.id) &&
                  g.rows.map((row) => (
                    <ApplicationRow
                      key={row.key}
                      row={row}
                      program={view.program}
                      people={contacts.get(firmKey(row.firm)) ?? []}
                      extras={extras}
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
            onClick={() => setView({ q: '', status: [], open: '', loc: [], cover: '' })}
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
