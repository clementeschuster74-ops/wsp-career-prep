import {
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
  type KeyboardEvent,
  type ReactNode,
} from 'react'
import { ArrowDownUp, Check, ChevronRight, SlidersHorizontal, X } from 'lucide-react'
import { cn } from '@/lib/utils'
import { StarIcon } from './MetaIcons'

// Filters for the Question Bank and Study Sessions. FilterMenu (below) is the list pages' Filters
// menu. FilterButtons is the same facets as rows of buttons (Asked on your list, Difficulty, Score,
// then Starred), used in the question page's Filters panel. Either way the facets narrow together;
// the Question Bank's take several options each (Hard or Medium).

export type FacetOption = { id: string; label: string; icon?: ReactNode }
// A facet takes one option at a time (picking another switches, the one that's on turns it off)
// unless `multi`: then options add up.
export type Facet = {
  key: string
  label: string
  options: FacetOption[]
  selected: string[]
  multi?: boolean
}

// Filters look like settings, not tabs: each set is one segmented control, its buttons joined
// inside a single thin border with dividers between them (topics are the separate pills). A button
// that is narrowing the list takes a light brand tint.
const group =
  'filter-options flex h-[30px] shrink-0 divide-x divide-control-border overflow-hidden rounded-md border border-control-border'
const button = (on: boolean) =>
  cn(
    'flex items-center gap-1.5 px-2.5 text-[11.5px] whitespace-nowrap transition-colors focus-visible:relative focus-visible:ring-2 focus-visible:ring-focus focus-visible:ring-inset focus-visible:outline-none',
    on
      ? 'bg-brand-soft font-medium text-ink-strong'
      : 'text-ink hover:bg-row hover:text-ink-strong',
  )

export function StarredToggle({ on, onChange }: { on: boolean; onChange: () => void }) {
  return (
    <div className={group}>
      <button type="button" aria-pressed={on} onClick={onChange} className={button(on)}>
        <StarIcon className="star-fill size-3.5" strokeWidth={2} />
        Starred
      </button>
    </div>
  )
}

// Every facet as a segmented control, then Starred.
export function FilterButtons({
  facets,
  starred,
  onToggle,
  onStarred,
}: {
  facets: Facet[]
  starred: boolean
  onToggle: (key: string, id: string) => void
  onStarred: () => void
}) {
  return (
    <div className="flex flex-wrap items-center gap-2">
      {facets.map((f) => (
        <div key={f.key} role="group" aria-label={f.label} className={group}>
          {f.options.map((o) => {
            const on = f.selected.includes(o.id)
            return (
              <button
                key={o.id}
                type="button"
                aria-pressed={on}
                onClick={() => onToggle(f.key, o.id)}
                className={button(on)}
              >
                {o.icon}
                {o.label}
              </button>
            )
          })}
        </div>
      ))}
      <StarredToggle on={starred} onChange={onStarred} />
    </div>
  )
}

export type FilterChip = { key: string; label: string; icon?: ReactNode; remove?: () => void }

// Only enabled items in this menu level participate in keyboard navigation.
const menuItems = (level: Element | null | undefined) =>
  level
    ? [
        ...level.querySelectorAll<HTMLElement>(':scope > * > [data-item], :scope > [data-item]'),
      ].filter((item) => !item.matches(':disabled'))
    : []

// The list page's filters, in the style of a search app's filter menu: one Filters button opens a
// menu of facets (plus Starred and Sort), each opening its options to the side. What's on shows
// beside the button as removable chips, so the list never hides that it's narrowed. A `multi` facet
// takes several options, as the buttons do; Sort always takes one.
export function FilterMenu({
  facets,
  starred,
  sort,
  chips,
  onToggle,
  onStarred,
  onClear,
}: {
  facets: (Facet & { icon: ReactNode })[]
  // Left out where a list can't be starred (Study Sessions), as is Sort where it has none.
  starred?: boolean
  // Left out where a list has no sort (Study Sessions).
  sort?: { options: readonly FacetOption[]; value: string; onChange: (id: string) => void }
  chips: FilterChip[]
  onToggle: (key: string, id: string) => void
  onStarred?: () => void
  onClear: () => void
}) {
  const [open, setOpen] = useState(false)
  // Which facet's options are open beside the menu.
  const [sub, setSub] = useState<string | null>(null)
  const rootRef = useRef<HTMLDivElement>(null)
  const buttonRef = useRef<HTMLButtonElement>(null)
  // Set when the keyboard opens a facet's options, so its first option takes focus once shown.
  const focusSub = useRef(false)
  const focusRoot = useRef<'first' | 'last' | null>(null)
  const close = () => {
    setOpen(false)
    setSub(null)
  }
  // On a short screen the menu opens upward when there's more room above the button than below,
  // and is held to that room (it scrolls inside, see index.css), so it never runs off the screen.
  const menuRef = useRef<HTMLDivElement>(null)
  useLayoutEffect(() => {
    const menu = menuRef.current
    if (!open || !menu || !buttonRef.current) return
    const b = buttonRef.current.getBoundingClientRect()
    // Below the phone's top bar, which the workspace's top margin makes room for
    const bar = parseFloat(getComputedStyle(menu.closest('.app-workspace') ?? menu).marginTop) || 0
    const below = window.innerHeight - b.bottom - 12
    const above = b.top - bar - 12
    const up = menu.offsetHeight > below && above > below
    menu.toggleAttribute('data-up', up)
    menu.style.setProperty('--menu-room', `${up ? above : below}px`)
  }, [open])
  useEffect(() => {
    if (!open || !focusRoot.current) return
    const items = menuItems(rootRef.current?.querySelector('[data-level="root"]'))
    items.at(focusRoot.current === 'last' ? -1 : 0)?.focus()
    focusRoot.current = null
  }, [open])

  useEffect(() => {
    if (!sub || !focusSub.current) return
    focusSub.current = false
    rootRef.current?.querySelector<HTMLElement>(`[data-level="${sub}"] [data-item]`)?.focus()
  }, [sub])

  useEffect(() => {
    if (!open) return
    const onPointerDown = (e: PointerEvent) => {
      if (!rootRef.current?.contains(e.target as Node)) close()
    }
    document.addEventListener('pointerdown', onPointerDown)
    return () => document.removeEventListener('pointerdown', onPointerDown)
  }, [open])

  // Arrow keys move within a level; Right opens a facet's options, Left and Escape step back out.
  const onKeyDown = (e: KeyboardEvent<HTMLDivElement>) => {
    const target = e.target as HTMLElement
    const level = target.closest('[data-level]')
    if (target === buttonRef.current && (e.key === 'ArrowDown' || e.key === 'ArrowUp')) {
      e.preventDefault()
      if (open) {
        const items = menuItems(rootRef.current?.querySelector('[data-level="root"]'))
        items.at(e.key === 'ArrowUp' ? -1 : 0)?.focus()
      } else {
        focusRoot.current = e.key === 'ArrowUp' ? 'last' : 'first'
        setOpen(true)
      }
      return
    }
    const items = menuItems(level)
    const i = items.indexOf(target)
    const facetKey = target.dataset.facet
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault()
      items[(i + (e.key === 'ArrowDown' ? 1 : items.length - 1)) % items.length]?.focus()
    } else if (e.key === 'ArrowRight' && facetKey) {
      e.preventDefault()
      setSub(facetKey)
      focusSub.current = true
    } else if (
      (e.key === 'ArrowLeft' || e.key === 'Escape') &&
      sub &&
      level?.getAttribute('data-level') === sub
    ) {
      e.preventDefault()
      rootRef.current?.querySelector<HTMLElement>(`[data-facet="${sub}"]`)?.focus()
      setSub(null)
    } else if (e.key === 'Escape') {
      e.preventDefault()
      close()
      buttonRef.current?.focus()
    }
  }

  const row =
    'flex w-full items-center gap-2.5 px-3 py-2 text-left text-[13px] text-ink-strong transition-colors hover:bg-row focus-visible:bg-row focus-visible:outline-none'
  const check = (on: boolean) => (
    <Check
      aria-hidden="true"
      className={cn('ml-auto size-3.5 shrink-0 text-ink-strong', !on && 'invisible')}
      strokeWidth={2.5}
    />
  )
  // A facet (or Sort) in the menu, with what it's set to under its name and its options beside it.
  const facetRow = (
    key: string,
    label: string,
    icon: ReactNode,
    value: string | undefined,
    options: readonly FacetOption[],
    isOn: (id: string) => boolean,
    pick: (id: string) => void,
    heading: string,
    multi: boolean,
  ) => (
    <div key={key} className="relative">
      <button
        type="button"
        role="menuitem"
        data-item
        data-facet={key}
        aria-haspopup="menu"
        aria-expanded={sub === key}
        onMouseEnter={() => setSub(key)}
        onClick={() => setSub(sub === key ? null : key)}
        className={cn(row, sub === key && 'bg-row')}
      >
        <span
          aria-hidden="true"
          className="flex size-4 shrink-0 items-center justify-center text-icon-muted"
        >
          {icon}
        </span>
        <span className="flex min-w-0 flex-col">
          {label}
          {value && <span className="text-[11.5px] text-muted">{value}</span>}
        </span>
        <ChevronRight
          aria-hidden="true"
          className="ml-auto size-4 shrink-0 text-icon-muted"
          strokeWidth={2}
        />
      </button>
      {sub === key && (
        <div
          role="menu"
          aria-label={label}
          data-level={key}
          className="absolute top-0 left-full z-40 ml-1 w-[220px] rounded-xl border border-card-border bg-surface py-1.5 shadow-lg"
        >
          <p className="px-3 pt-1 pb-1.5 text-[11.5px] font-medium text-muted">{heading}</p>
          {options.map((o) => (
            <button
              key={o.id}
              type="button"
              role={multi ? 'menuitemcheckbox' : 'menuitemradio'}
              data-item
              aria-checked={isOn(o.id)}
              onClick={() => pick(o.id)}
              className={row}
            >
              {o.icon && (
                <span
                  aria-hidden="true"
                  className="flex size-4 shrink-0 items-center justify-center"
                >
                  {o.icon}
                </span>
              )}
              {o.label}
              {check(isOn(o.id))}
            </button>
          ))}
        </div>
      )}
    </div>
  )

  const on = chips.length
  return (
    <div className="flex flex-wrap items-center gap-2">
      <div ref={rootRef} className="relative" onKeyDown={onKeyDown}>
        <button
          ref={buttonRef}
          type="button"
          aria-haspopup="menu"
          aria-expanded={open}
          aria-label={on ? `Filters (${on} on)` : 'Filters'}
          onClick={(event) => {
            if (open) close()
            else {
              if (event.detail === 0) focusRoot.current = 'first'
              setOpen(true)
            }
          }}
          className={cn(
            'touch-target flex min-h-[38px] items-center gap-1.5 rounded-lg border px-3 text-[13px] transition-colors',
            open
              ? 'border-ink-strong bg-ink-strong text-on-ink'
              : 'border-control-border text-ink hover:bg-row hover:text-ink-strong',
          )}
        >
          <SlidersHorizontal className="size-3.5" strokeWidth={2} />
          Filters
          {on > 0 && (
            <span
              aria-hidden="true"
              className={cn(
                'enter-pop flex h-4 min-w-4 items-center justify-center rounded-full px-1 text-[10.5px] font-semibold tabular-nums',
                open ? 'bg-on-ink text-ink-strong' : 'bg-ink-strong text-on-ink',
              )}
            >
              {on}
            </span>
          )}
        </button>
        {open && (
          <div
            ref={menuRef}
            role="menu"
            aria-label="Filters"
            data-level="root"
            className="absolute top-full left-0 z-30 mt-1.5 w-[250px] rounded-xl border border-card-border bg-surface py-1.5 shadow-lg data-up:top-auto data-up:bottom-full data-up:mt-0 data-up:mb-1.5"
          >
            {facets.map((f) =>
              facetRow(
                f.key,
                f.label,
                f.icon,
                // What's on, e.g. "Hard, Medium"
                f.options
                  .filter((o) => f.selected.includes(o.id))
                  .map((o) => o.label)
                  .join(', '),
                f.options,
                (id) => f.selected.includes(id),
                (id) => onToggle(f.key, id),
                'Filter by',
                !!f.multi,
              ),
            )}
            {onStarred && (
              <button
                type="button"
                role="menuitemcheckbox"
                data-item
                aria-checked={!!starred}
                onMouseEnter={() => setSub(null)}
                onClick={onStarred}
                className={row}
              >
                <span
                  aria-hidden="true"
                  className="flex size-4 shrink-0 items-center justify-center text-icon-muted"
                >
                  <StarIcon className={cn('size-4', starred && 'fill-current text-mark-star')} />
                </span>
                Starred
                {check(!!starred)}
              </button>
            )}
            {sort &&
              facetRow(
                'sort',
                'Sort',
                <ArrowDownUp className="size-4" strokeWidth={1.75} />,
                sort.options.find((o) => o.id === sort.value)?.label,
                sort.options,
                (id) => id === sort.value,
                sort.onChange,
                'Sort by',
                false,
              )}
            <div className="my-1.5 h-px bg-card-border" />
            <button
              type="button"
              role="menuitem"
              data-item
              disabled={on === 0}
              onMouseEnter={() => setSub(null)}
              onClick={onClear}
              className={cn(
                row,
                'text-level-hard disabled:text-icon-faint disabled:hover:bg-transparent',
              )}
            >
              Clear all
            </button>
          </div>
        )}
      </div>
      {chips.map((c) => (
        <span
          key={c.key}
          className="enter-pop relative flex h-[26px] items-center gap-1.5 rounded-full bg-tab pr-1 pl-2.5 text-[12px] text-ink"
        >
          {c.icon}
          {c.label}
          {/* Up to 900px its hit area is the whole chip, 44px tall. */}
          {c.remove && (
            <button
              type="button"
              aria-label={`Remove ${c.label}`}
              onClick={c.remove}
              className="flex size-4 items-center justify-center rounded-full text-icon-muted transition-colors hover:text-ink-strong max-[900px]:after:absolute max-[900px]:after:inset-x-0 max-[900px]:after:top-1/2 max-[900px]:after:h-11 max-[900px]:after:-translate-y-1/2"
            >
              <X className="size-3" strokeWidth={2.25} />
            </button>
          )}
        </span>
      ))}
      {on > 1 && (
        <button
          type="button"
          onClick={onClear}
          className="touch-target text-[12px] text-muted underline-offset-2 hover:text-ink-strong hover:underline"
        >
          Clear all
        </button>
      )}
    </div>
  )
}
