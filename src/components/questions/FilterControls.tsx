import {
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
  type KeyboardEvent,
  type ReactNode,
} from 'react'
import { ArrowDownUp, ChevronRight, SlidersHorizontal, X } from 'lucide-react'
import { makeRoomBelow } from '@/lib/dropDown'
import { cn } from '@/lib/utils'
import { StarIcon, Tooltip } from './MetaIcons'

// Filters for the Question Bank and Study Sessions. FilterMenu (below) is the list pages' Filters
// menu. FilterButtons is the same facets as rows of buttons (Asked on your list, Difficulty, Score),
// used in the question page's Filters panel, with the study states after them as its children.
// Either way the facets narrow together; the Question Bank's take several options each (Hard or
// Medium).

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
    'flex items-center gap-1.5 px-2.5 text-[13px] whitespace-nowrap transition-colors focus-visible:relative focus-visible:ring-2 focus-visible:ring-focus focus-visible:ring-inset focus-visible:outline-none',
    on
      ? 'bg-brand-soft font-medium text-ink-strong'
      : 'text-ink hover:bg-row hover:text-ink-strong',
  )

// Every facet as a segmented control; `children` follow them in the same row.
export function FilterButtons({
  facets,
  onToggle,
  children,
}: {
  facets: Facet[]
  onToggle: (key: string, id: string) => void
  children?: ReactNode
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
      {children}
    </div>
  )
}

export type FilterChip = { key: string; label: string; icon?: ReactNode; remove?: () => void }

// A filter that's on, as its glyph alone (the same one its rows show), filled like a pressed toggle;
// the words are its tooltip and name. With `remove` it's a button that takes the filter off; without,
// it only reports. A filter with no glyph (a search, a status) keeps its words.
export function FilterItem({
  label,
  icon,
  remove,
  side = 'top-start',
}: Omit<FilterChip, 'key'> & { side?: 'top-start' | 'top-end' }) {
  const look = cn(
    'flex h-[30px] items-center justify-center rounded-md bg-brand-soft text-[13px] text-ink-strong [&>svg]:size-4',
    icon ? 'w-[30px]' : 'gap-1.5 px-2.5',
  )
  return (
    <Tooltip label={remove ? `Remove ${label}` : label} side={side}>
      {remove ? (
        <button
          type="button"
          aria-label={`Remove ${label}`}
          onClick={remove}
          className={cn(look, 'touch-target enter-pop transition-colors hover:bg-row')}
        >
          {icon ?? (
            <>
              {label}
              <X aria-hidden="true" className="size-3 text-icon-muted" strokeWidth={2.25} />
            </>
          )}
        </button>
      ) : (
        <span className={cn(look, 'enter-pop')}>
          {icon}
          <span className={cn(icon && 'sr-only')}>{label}</span>
        </span>
      )}
    </Tooltip>
  )
}

// Only enabled items in this menu level participate in keyboard navigation.
const menuItems = (level: Element | null | undefined) =>
  level
    ? [
        ...level.querySelectorAll<HTMLElement>(':scope > * > [data-item], :scope > [data-item]'),
      ].filter((item) => !item.matches(':disabled'))
    : []

// The list page's filters, in the style of a search app's filter menu: one icon button opens a menu
// of facets (plus Starred and Sort), each opening its options to the side. The button carries a dot
// while anything is on, and what's on shows beside it as removable glyphs, so the list never hides
// that it's narrowed. A `multi` facet takes several options, as the buttons do; Sort always takes one.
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
  // The menu always opens downward; on a short screen the page scrolls up to make room, and the
  // menu is held to the room there is (it scrolls inside, see index.css), so it never runs off.
  const menuRef = useRef<HTMLDivElement>(null)
  useLayoutEffect(() => {
    const menu = menuRef.current
    const button = buttonRef.current
    if (!open || !menu || !button) return
    // From the button's foot to the menu's top, then 6px clear of the window's edge
    const gap = menu.getBoundingClientRect().top - button.getBoundingClientRect().bottom + 6
    menu.style.setProperty('--menu-room', `${makeRoomBelow(button, menu.offsetHeight, gap)}px`)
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
    'flex w-full items-center gap-2.5 rounded-md px-3 py-2 text-left text-[13px] text-ink-strong transition-colors hover:bg-row focus-visible:bg-row aria-checked:bg-brand-soft aria-checked:font-semibold aria-checked:text-brand'

  // A facet (or Sort) in the menu, with what it's set to under its name and its options beside it.
  const facetRow = (
    key: string,
    label: string,
    icon: ReactNode,
    value: string | undefined,
    options: readonly FacetOption[],
    isOn: (id: string) => boolean,
    pick: (id: string) => void,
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
        // A click opens it (after a hover had already opened it, a toggle would shut it).
        onMouseEnter={() => setSub(key)}
        onClick={() => setSub(key)}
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
          {value && <span className="text-[13px] text-muted">{value}</span>}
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
          className="absolute top-0 left-full z-40 ml-2.5 w-[220px] rounded-xl border border-card-border bg-surface p-1.5 shadow-lg"
        >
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
            </button>
          ))}
        </div>
      )}
    </div>
  )

  // What's on: the chips, and Starred (a menu item, with no chip of its own).
  const on = chips.length + (starred ? 1 : 0)
  return (
    <div data-filter-menu className="flex flex-wrap items-center gap-2">
      <div ref={rootRef} className="relative" onKeyDown={onKeyDown}>
        <Tooltip label="Filters" side="bottom-start">
          <button
            ref={buttonRef}
            type="button"
            aria-haspopup="menu"
            aria-expanded={open}
            aria-label={on ? `Filters, ${on} on` : 'Filters'}
            onClick={(event) => {
              if (open) close()
              else {
                if (event.detail === 0) focusRoot.current = 'first'
                setOpen(true)
              }
            }}
            className={cn(
              'touch-target relative flex size-[38px] items-center justify-center rounded-lg border transition-colors',
              open
                ? 'border-ink-strong bg-ink-strong text-on-ink'
                : 'border-control-border text-ink hover:bg-row hover:text-ink-strong',
            )}
          >
            <SlidersHorizontal aria-hidden="true" className="size-4" strokeWidth={2} />
            {on > 0 && (
              <span
                aria-hidden="true"
                className={cn(
                  'enter-pop absolute top-[5px] right-[5px] size-2.5 rounded-full bg-brand ring-2',
                  open ? 'ring-ink-strong' : 'ring-surface',
                )}
              />
            )}
          </button>
        </Tooltip>
        {open && (
          <div
            ref={menuRef}
            role="menu"
            aria-label="Filters"
            data-level="root"
            className="absolute top-full left-0 z-30 mt-1.5 w-[250px] rounded-xl border border-card-border bg-surface p-1.5 shadow-lg"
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
                  <StarIcon
                    className={cn('size-4', starred && 'fill-mark-star-fill text-mark-star')}
                  />
                </span>
                Starred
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
                false,
              )}
            <div className="-mx-1.5 my-1.5 h-px bg-card-border" />
            <button
              type="button"
              role="menuitem"
              data-item
              disabled={on === 0}
              onMouseEnter={() => setSub(null)}
              onClick={onClear}
              className={cn(
                row,
                'text-weak disabled:text-icon-faint disabled:hover:bg-transparent',
              )}
            >
              Clear filters
            </button>
          </div>
        )}
      </div>
      {/* (their tooltips end at the item, so the last one can't run off a phone) */}
      {chips.map(({ key, ...c }) => (
        <FilterItem key={key} side="top-end" {...c} />
      ))}
    </div>
  )
}
