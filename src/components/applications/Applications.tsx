import { Play } from 'lucide-react'
import { useRef, useState, type ReactNode } from 'react'
import { flushSync } from 'react-dom'
import { filterControl, filterLabel, Filter, MultiFilter } from './Filters'
import { PinnedHeader } from './PinnedHeader'
import { StatusMenu } from './StatusMenu'
import {
  cleanLink,
  COVER_LETTER,
  dayLabel,
  openStatus,
  placesOf,
  PROGRAMS,
  applicationsSaved,
  recentlyOpened,
  blankApplication,
  removeApplication,
  saveApplication,
  STAGES,
  toggleStar,
  useApplications,
  type Application,
  type CoverLetter,
  type ProgramId,
  type Stage,
} from '@/data/applications'
import { StarIcon } from '@/components/questions/MetaIcons'
import { FIRM_GROUPS, firmKey, listedFirm, type FirmGroupId } from '@/data/firms'
import { programName } from '@/data/programName'
import { postingsFor, useJobFeeds, type FeedPosting } from '@/data/jobFeeds'
import { motionDuration, reducedMotion, token } from '@/lib/motion'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { cn, rovingTabs } from '@/lib/utils'

// The application tracker, laid out like Trackr's and with nothing Trackr lacks: one tab per
// recruiting program, a table of every listed bank grouped Bulge Bracket, Elite Boutique, Middle
// Market and Regionals. Each row is a firm with the student's status, set right there, and the
// program: its name and posting, when it opens and closes, the latest stage, locations, last
// year's opening, materials and notes. Those come from the firm's own careers site (see jobFeeds)
// and from what the student saved before the tracker matched Trackr (what they wrote wins; entries
// at firms not listed stay saved, not shown). A firm with several postings folds the rest under
// its row. The program, search and filters are in the URL
// (/applications?program=sa-2028&status=applied&q=lazard).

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

// A row: a listed firm not tracked in this program yet, or one application; with the firm's
// postings on its careers site in this program (on its first row only, so none shows twice).
// live: the firm's boards are read, so no posting means none is open
type Row = { key: string; firm: string; app?: Application; postings: FeedPosting[]; live?: boolean }

// What a row shows: the student's own program name, link, dates and locations, each one they left
// empty taken from the firm's newest posting (its link only with its name, so a name the student
// wrote never links to another program; a posting that has come down, no link). Its closing date is
// the deadline the board gives, or the day the posting came down.
function shownOf({ app, postings: [p] }: Row) {
  return {
    role: app?.role || p?.role || '',
    link: app?.link || (!app?.role && p && !p.closed && cleanLink(p.url)) || '',
    opens: app?.opens || p?.opened || null,
    closes: app?.closes ?? p?.closes ?? null,
    locations: app?.locations || p?.location || '',
  }
}
const collator = new Intl.Collator('en', { sensitivity: 'base' })
const list = (param: string | null) => (param ? param.split(',').filter(Boolean) : [])

// Column headings, as Trackr's, the dates in a word so the whole table fits a full-screen window.
const COLUMNS = [
  'My status',
  'Company name',
  'Program name',
  'Opens',
  'Closes',
  'Latest stage',
  'Locations',
  'Last year',
  'Materials',
  'Notes',
] as const

// A table cell: hairline rules between cells, like a spreadsheet; text centered.
const cell = 'border-t border-l border-card-border px-2.5 py-0.5 text-center whitespace-nowrap'
// Text columns (latest stage, locations). A row stays one line, like Trackr's; long text widens its
// column. Notes alone wrap, so one long note doesn't push the table wider than the window.
const text = cn(cell, 'min-w-[100px]')
// Date cells: green while open, blue when it opened in the last week (bold, it's news).
const fill = {
  open: 'bg-date-open text-on-date-open',
  recent: 'bg-date-soon font-semibold text-on-date-soon',
}

// A program's name in its short form ("Summer Analyst · FIG · London"); the full title stays as the
// tooltip and in the accessible name. Linked to its posting (a new tab) when there is one.
function ProgramName({ href, name }: { href?: string; name: string }) {
  const short = programName(name)
  const full = short === name ? null : <span className="sr-only"> ({name})</span>
  if (!href) {
    return (
      <span title={name}>
        {short}
        {full}
      </span>
    )
  }
  return (
    <a
      href={href}
      target="_blank"
      rel="noopener noreferrer"
      title={name}
      className="rounded text-brand underline-offset-2 hover:underline"
    >
      {short}
      {full}
      <span className="sr-only"> (opens in a new tab)</span>
    </a>
  )
}

// The opening date: green while open, blue in its first week.
function OpensCell({ opens, closes }: { opens: string | null; closes: string | null }) {
  const open = openStatus({ opens, closes })
  const recent = recentlyOpened({ opens, closes })
  return (
    <td className={cn(cell, 'tabular-nums', open === 'open' && (recent ? fill.recent : fill.open))}>
      {opens && dayLabel(opens)}
      {open === 'open' && (
        <span className="sr-only">{recent ? ' (recently opened)' : ' (open now)'}</span>
      )}
    </td>
  )
}

// One place by name; several as a count, listed on hover and to screen readers.
function PlacesCell({ locations }: { locations: string }) {
  const places = placesOf(locations)
  return (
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
  )
}

// The program column: one line, like Trackr's, up to a width that keeps the dates in view; a
// longer name (banks' own titles run to 100 characters) wraps.
function ProgramCell({ children }: { children: ReactNode }) {
  return (
    <td className={cell}>
      <div className="mx-auto w-max">{children}</div>
    </td>
  )
}

// A folded group's rows stay in the table, collapsed: still sizing the columns, so the columns keep
// their widths as groups fold and open, but hidden from view, focus and screen readers.
function ApplicationRow({
  row,
  program,
  folded,
}: {
  row: Row
  program: ProgramId
  folded: boolean
}) {
  const { app, firm, postings } = row
  const shown = shownOf(row)
  // A firm with several postings in this program folds the rest under its row, like Trackr.
  const [expanded, setExpanded] = useState(false)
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
  const open = openStatus(shown)
  // An empty cell in a posting's own row, keeping the columns in step.
  const blank = (className = cell) => <td className={className} />
  return (
    <>
      {/* Each row paints its own background so the pinned status cell can take it (bg-inherit). */}
      <tr
        inert={folded}
        className={cn(
          folded && 'collapse',
          'bg-surface text-[14px] text-ink-strong even:bg-row hover:bg-brand-soft',
          expanded && 'bg-brand-soft even:bg-brand-soft',
        )}
      >
        {/* Pinned left; raised over the rows and the pinned header while its menu is open. */}
        {/* The star, then the status, every line starting at the left like a book's */}
        <td className="sticky left-0 z-[5] border-t border-r border-card-border bg-inherit p-0 has-[[aria-expanded=true]]:z-40">
          <div className="flex items-center pl-1.5">
            {/* Starred, the bank's dates show on Home. */}
            <button
              type="button"
              aria-pressed={!!app?.starred}
              aria-label={`Star ${firm}`}
              onClick={() => toggleStar(firm, program, app)}
              className="-my-0.5 flex size-7 shrink-0 items-center justify-center rounded text-icon-muted transition-colors hover:text-ink-strong pointer-coarse:size-11"
            >
              <StarIcon className="star-fill size-[18px]" />
            </button>
            <div className="min-w-0 flex-1">
              <StatusMenu value={stage} label={`My status, ${name}`} onChange={setStage} />
            </div>
          </div>
        </td>
        <th scope="row" className={cn(cell, 'text-left font-normal')}>
          {firm}
        </th>
        <ProgramCell>
          {postings.length > 1 && (
            <button
              type="button"
              aria-expanded={expanded}
              aria-label={`All ${postings.length} postings at ${firm}`}
              onClick={() => setExpanded(!expanded)}
              className="-my-1 mr-1 inline-flex size-5 items-center justify-center rounded align-[-4px] text-ink-strong hover:bg-brand-soft pointer-coarse:size-11 pointer-coarse:align-middle"
            >
              <Play
                aria-hidden="true"
                className={cn(
                  'size-2.5 transition-transform motion-reduce:transition-none',
                  expanded && 'rotate-90',
                )}
                fill="currentColor"
                strokeWidth={0}
              />
            </button>
          )}
          {shown.role || shown.link || !row.live ? (
            <ProgramName
              href={shown.link || undefined}
              name={shown.role || (shown.link ? 'Posting' : '')}
            />
          ) : (
            // The firm's boards are read and nothing is posted in this program: closed or not yet open
            <span className="text-muted">Not open</span>
          )}
          {postings.length > 1 && (
            <span
              aria-hidden="true"
              className="ml-1.5 inline-block min-w-5 rounded-full border border-control-border px-1.5 text-[13px] leading-4 text-muted tabular-nums"
            >
              {postings.length}
            </span>
          )}
        </ProgramCell>
        <OpensCell opens={shown.opens} closes={shown.closes} />
        <td
          className={cn(
            cell,
            'tabular-nums',
            shown.closes && open === 'open' && fill.open,
            open === 'closed' && 'text-muted',
          )}
        >
          {shown.closes && dayLabel(shown.closes)}
          {shown.closes && open === 'open' && <span className="sr-only"> (open now)</span>}
        </td>
        <td className={text}>{app?.latest}</td>
        <PlacesCell locations={shown.locations} />
        <td className={cn(cell, 'tabular-nums')}>{app?.lastYear && dayLabel(app.lastYear)}</td>
        {/* What to send beyond a resume: CL when a cover letter is required. */}
        <td className={cell}>
          {app?.coverLetter === 'required' && (
            <abbr title="Cover letter required" className="no-underline">
              CL
            </abbr>
          )}
        </td>
        {/* The notes' first line; the details hold the rest. */}
        <td className={cn(cell, 'max-w-[240px] min-w-[180px] text-left whitespace-normal')}>
          {app?.notes.split('\n')[0]}
        </td>
      </tr>
      {/* The firm's other postings, one row each: name, opening date, locations. */}
      {expanded &&
        postings.slice(1).map((p) => {
          const link = cleanLink(p.url)
          return (
            <tr
              key={p.id}
              inert={folded}
              className={cn('bg-brand-soft text-[14px] text-ink-strong', folded && 'collapse')}
            >
              <td className="sticky left-0 z-[5] border-t border-r border-card-border bg-inherit" />
              <td className={cell}>
                <span className="sr-only">{firm}</span>
              </td>
              <ProgramCell>
                <ProgramName href={(!p.closed && link) || undefined} name={p.role} />
              </ProgramCell>
              <OpensCell opens={p.opened} closes={p.closes} />
              <td className={cn(cell, 'tabular-nums', p.closed && 'text-muted')}>
                {p.closes && dayLabel(p.closes)}
              </td>
              {blank(text)}
              <PlacesCell locations={p.location} />
              {blank()}
              {blank()}
              {blank(text)}
            </tr>
          )
        })}
    </>
  )
}

export function Applications() {
  const apps = useApplications()
  const feed = useJobFeeds()
  const [frame, setFrame] = useState<HTMLDivElement | null>(null)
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
  // Groups the student folded; all open at first, like Trackr's.
  const [fold, setFold] = useState<Partial<Record<FirmGroupId, boolean>>>({})
  const table = useRef<HTMLTableElement>(null)
  const folding = useRef(false)
  const toggle = (id: FirmGroupId) => {
    const flip = () => flushSync(() => setFold((f) => ({ ...f, [id]: !f[id] })))
    const body = table.current?.querySelector<HTMLElement>(`tbody[data-group="${id}"]`)
    if (!body?.animate || reducedMotion()) return flip()
    if (folding.current) return
    folding.current = true
    void foldGroup(body, !fold[id], flip).finally(() => (folding.current = false))
  }

  const inProgram = apps.filter((a) => a.program === view.program)
  // Every listed firm, in its tier's ranked order: each application at it in this program (by
  // role), or the firm alone.
  const groups: { id: FirmGroupId; label: string; rows: Row[] }[] = FIRM_GROUPS.map((g) => ({
    id: g.id,
    label: g.label,
    rows: g.firms.flatMap((firm): Row[] => {
      const at = inProgram
        .filter((a) => listedFirm(a.firm)?.name === firm)
        .sort((a, b) => collator.compare(a.role, b.role))
      const postings = postingsFor(feed.postings, firm, view.program)
      const live = feed.status === 'ready' && feed.firms.has(firm)
      // Keyed by the firm and place, so the row (and focus on its status) stays put when its
      // first status is set.
      return at.length
        ? at.map((app, i) => ({
            key: `${firm}-${i}`,
            firm: app.firm,
            app,
            postings: i ? [] : postings,
            live,
          }))
        : [{ key: `${firm}-0`, firm, postings, live }]
    }),
  }))

  // The places the table shows in this program, once each, A to Z (and the one in the address, so
  // the filter shows it even when nothing there has it any more).
  const places = new Map<string, string>()
  const allRows = groups.flatMap((g) => g.rows)
  for (const p of [...allRows.flatMap((r) => placesOf(shownOf(r).locations)), ...view.loc])
    if (!places.has(p.toLowerCase())) places.set(p.toLowerCase(), p)
  const locations = [...places.values()].sort(collator.compare).map((p) => ({ id: p, label: p }))

  const query = firmKey(view.q)
  const loc = view.loc.map((p) => p.toLowerCase())
  const matches = (row: Row) => {
    const { firm, app } = row
    const s = shownOf(row)
    return (
      (!view.status.length || view.status.includes(app?.stage ?? 'not-applied')) &&
      (!view.open || (view.open === 'recent' ? recentlyOpened(s) : openStatus(s) === 'open')) &&
      (!loc.length || placesOf(s.locations).some((p) => loc.includes(p.toLowerCase()))) &&
      (!view.cover || app?.coverLetter === view.cover) &&
      firmKey(`${firm} ${s.role} ${s.locations}`).includes(query)
    )
  }
  const shown = groups
    .map((g) => ({ ...g, rows: g.rows.filter(matches) }))
    .filter((g) => g.rows.length)
  const folded = ({ id }: (typeof shown)[number]) => !!fold[id]

  const columns = COLUMNS
  const program = PROGRAMS.find((p) => p.id === view.program)!

  return (
    // A container, so the tabs, filters and table fit the room the page has (beside an open sidebar
    // or not), not the window.
    // The page scrolls as usual; the table's column headings stay pinned at the top of the window
    // (PinnedHeader), and a table wider than the page scrolls sideways inside its frame.
    <div className="page-wide @container mx-auto pt-6 pb-16">
      <h1 className="page-display text-center text-[32px] leading-10 font-semibold tracking-[-0.035em] text-ink-strong">
        Applications Tracker
      </h1>
      {/* Always there, so screen readers announce the line when it appears */}
      <p role="status" className="text-center text-[13px] leading-snug text-card-body empty:hidden">
        {!applicationsSaved() &&
          "Your latest change isn't saved: this browser's storage is blocked or full. It stays only until you close this tab."}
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

      {/* Search and filters, each named above it. */}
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
          empty="No locations yet"
          onChange={(loc) => setView({ loc })}
        />
        <Filter
          label="Cover letter"
          value={view.cover}
          options={COVER_LETTER}
          onChange={(cover) => setView({ cover })}
        />
      </div>

      {shown.length ? (
        // A spreadsheet: one line per row; the frame scrolls only sideways.
        <div className="mt-2">
          <PinnedHeader frame={frame} labels={columns} />
          <div
            ref={setFrame}
            className="relative overflow-x-auto rounded-lg border border-card-border"
          >
            <table ref={table} className="w-full border-separate border-spacing-0 bg-surface">
              <caption className="sr-only">{program.label}</caption>
              <thead>
                <tr>
                  {columns.map((c, i) => (
                    <th
                      key={c}
                      scope="col"
                      className={cn(
                        'h-8 bg-grid-head px-2.5 text-center text-[14px] font-bold whitespace-nowrap text-on-grid',
                        i === 0 && 'sticky left-0 z-20 w-[224px] min-w-[224px]',
                        i <= 1 && 'text-left',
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
                <tbody key={g.id} data-group={g.id}>
                  <tr>
                    <th
                      colSpan={columns.length}
                      scope="rowgroup"
                      className="bg-grid-band p-0 text-left font-normal"
                    >
                      <button
                        type="button"
                        aria-expanded={!folded(g)}
                        onClick={() => toggle(g.id)}
                        className="flex min-h-6 w-full items-center text-left text-[14px] text-on-grid hover:bg-grid-head focus-visible:outline-offset-[-3px]!"
                      >
                        {/* Pinned left, so the label stays in view as the table scrolls sideways. */}
                        <span className="sticky left-3 flex items-center gap-2">
                          <FoldIcon open={!folded(g)} />
                          {g.label}
                        </span>
                      </button>
                    </th>
                  </tr>
                  {g.rows.map((row) => (
                    <ApplicationRow
                      key={row.key}
                      row={row}
                      program={view.program}
                      folded={folded(g)}
                    />
                  ))}
                </tbody>
              ))}
            </table>
          </div>
        </div>
      ) : (
        <div className="mx-auto mt-12 max-w-md text-center">
          <h2 className="text-[15px] font-semibold text-ink-strong">
            {view.q.trim()
              ? `Nothing matches “${view.q.trim()}”`
              : `Nothing in ${program.label} matches these filters`}
          </h2>
        </div>
      )}
    </div>
  )
}

// A tier band's plus: while the group is open it turns a half turn and its upright stroke folds away, leaving a minus.
function FoldIcon({ open }: { open: boolean }) {
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={3}
      strokeLinecap="round"
      className={cn(
        'size-3.5 shrink-0 transition-[rotate] duration-(--motion-disclosure)',
        open && 'rotate-180',
      )}
    >
      <path d="M5 12h14" />
      <path
        d="M12 5v14"
        className={cn(
          'origin-center transition-[scale] duration-(--motion-disclosure)',
          open && 'scale-y-0',
        )}
      />
    </svg>
  )
}

// Folds a tier group open or shut: its rows fade while the groups below slide by their height,
// over them when closing and off them when opening; `flip` changes the state at the right moment
// (after closing, before opening). The groups below are raised over the pinned status cells.
async function foldGroup(body: HTMLElement, closing: boolean, flip: () => void) {
  const options = { duration: motionDuration('disclosure'), easing: token('ease-out') }
  const later: HTMLElement[] = []
  for (let n = body.nextElementSibling; n; n = n.nextElementSibling)
    if (n instanceof HTMLElement) later.push(n)
  if (!closing) flip()
  const rows = [...body.children].slice(1) as HTMLElement[]
  const h = rows.reduce((sum, r) => sum + r.offsetHeight, 0)
  const raised = later.map((b) => {
    b.style.position = 'relative'
    b.style.zIndex = '6'
    const shift = closing ? ['none', `translateY(${-h}px)`] : [`translateY(${-h}px)`, 'none']
    return b.animate(
      shift.map((transform) => ({ transform })),
      { ...options, fill: 'forwards' },
    )
  })
  const fades = rows.map((r) =>
    r.animate(closing ? [{ opacity: 1 }, { opacity: 0 }] : [{ opacity: 0 }, { opacity: 1 }], {
      ...options,
      fill: 'forwards',
    }),
  )
  await Promise.allSettled([...raised, ...fades].map((a) => a.finished))
  if (closing) flip()
  for (const a of [...raised, ...fades]) a.cancel()
  for (const b of later) b.style.position = b.style.zIndex = ''
}
