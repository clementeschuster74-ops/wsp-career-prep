import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { test } from 'vitest'
import { FilterMenu, type Facet, type FacetOption } from '@/components/questions/FilterControls'
import { DIFFICULTIES, LIST_TIERS, SCORE_BANDS, SORTS } from '@/data/questionMeta'
import { SESSION_STATUSES } from '@/data/sessionStatus'

// Real output of src/components/questions/FilterControls.tsx's FilterMenu for the native parity
// test (Apple/Tests/FilterControlsTests.swift): what the button, the menu, each facet's options,
// the chips and the inline Clear all show for the Question Bank's real facets and sorts and Study
// Sessions' statuses, and where focus goes and what is called for key sequences pressed in the
// rendered menu. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/filter-controls.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

type Spec = {
  name: string
  facets: { key: string; label: string; selected: string[]; options: FacetOption[]; multi?: boolean }[]
  starred?: boolean
  sort?: { options: FacetOption[]; value: string }
  chips: { key: string; label: string; removable: boolean }[]
}

// The Question Bank's facets as QuestionBank.tsx builds them: all three Frequency options (Rarely
// asked too), each facet taking several options at once (`multi`).
const bank = (tiers: string[], difficulties: string[], scores: string[]) => [
  {
    key: 'tiers',
    label: 'Frequency',
    multi: true,
    selected: tiers,
    options: LIST_TIERS.map((t) => ({ id: t.id, label: t.label })),
  },
  {
    key: 'difficulties',
    label: 'Difficulty',
    multi: true,
    selected: difficulties,
    options: DIFFICULTIES.map((d) => ({ id: d.id, label: d.label })),
  },
  {
    key: 'scores',
    label: 'Score',
    multi: true,
    selected: scores,
    options: SCORE_BANDS.map((b) => ({ id: b.id, label: b.label })),
  },
]
const sorts = (value: string) => ({ options: SORTS.map((s) => ({ ...s })), value })
const sortLabel = (id: string) => SORTS.find((s) => s.id === id)!.label

const specs: Spec[] = [
  { name: 'bank, nothing on', facets: bank([], [], []), sort: sorts('number'), chips: [] },
  {
    name: 'bank, one on',
    facets: bank([], ['easy'], []),
    sort: sorts('number'),
    chips: [{ key: 'difficulty', label: 'Easy', removable: true }],
  },
  {
    name: 'bank, four on',
    facets: bank(['usually'], ['hard'], ['almost']),
    sort: sorts('score-desc'),
    chips: [
      { key: 'tier', label: 'Often asked', removable: true },
      { key: 'difficulty', label: 'Hard', removable: true },
      { key: 'score', label: 'Score Almost There', removable: true },
      { key: 'sort', label: sortLabel('score-desc'), removable: true },
    ],
  },
  // Options within a facet add up, so a facet's value lists them all
  {
    name: 'bank, several in a facet',
    facets: bank(['always', 'usually'], ['hard', 'medium'], ['shaky', 'almost']),
    sort: sorts('number'),
    chips: [
      { key: 'tier-always', label: 'Always asked', removable: true },
      { key: 'tier-usually', label: 'Often asked', removable: true },
      { key: 'hard', label: 'Hard', removable: true },
      { key: 'medium', label: 'Medium', removable: true },
      { key: 'score-shaky', label: 'Score Shaky', removable: true },
      { key: 'score-almost', label: 'Score Almost There', removable: true },
    ],
  },
  {
    name: 'bank, sort only',
    facets: bank([], [], ['none']),
    sort: sorts('asked-asc'),
    chips: [
      { key: 'concept', label: 'Testing: Working capital', removable: true },
      { key: 'score', label: 'Not Drilled', removable: true },
      { key: 'sort', label: sortLabel('asked-asc'), removable: true },
    ],
  },
  {
    name: 'sessions',
    facets: [
      {
        key: 'status',
        label: 'Status',
        selected: ['in-progress'],
        options: SESSION_STATUSES.map((f) => ({ id: f.id, label: f.label })),
      },
    ],
    chips: [
      {
        key: 'in-progress',
        label: SESSION_STATUSES.find((f) => f.id === 'in-progress')!.label,
        removable: true,
      },
    ],
  },
  {
    name: 'starred off',
    facets: bank([], [], []),
    starred: false,
    sort: sorts('number'),
    chips: [{ key: 'fixed', label: 'Always asked', removable: false }],
  },
  { name: 'starred on', facets: bank(['always'], [], []), starred: true, chips: [] },
  // FilterControls.test.tsx's own menu.
  {
    name: 'web test',
    facets: [
      { key: 'status', label: 'Status', selected: [], options: [{ id: 'complete', label: 'Complete' }] },
      { key: 'difficulty', label: 'Difficulty', selected: [], options: [{ id: 'easy', label: 'Easy' }] },
    ],
    chips: [],
  },
]

// Key sequences pressed from the focused Filters button.
const sequences = [
  ['{ArrowDown}', '{ArrowUp}', '{ArrowRight}', '{Enter}', '{Escape}', '{Escape}'],
  ['{ArrowUp}', '{ArrowDown}', '{ArrowDown}', '{ArrowRight}', '{ArrowDown}', '{ArrowDown}', '{ArrowDown}', '{ArrowDown}', '{ArrowDown}', '{ArrowUp}', '{ArrowLeft}', '{ArrowLeft}', '{Escape}'],
  ['{Enter}', '{ArrowDown}', '{Enter}', '{ArrowDown}', '{ArrowUp}', '{Enter}', '{Escape}', '{Enter}', '{Enter}'],
  ['{ArrowUp}', '{Enter}', '{ArrowUp}', '{ArrowRight}', '{Enter}', '{ArrowUp}', '{ArrowUp}', '{ArrowRight}', '{ArrowUp}', '{Enter}', '{Escape}', '{ArrowDown}', '{ArrowDown}', '{ArrowDown}', '{ArrowDown}', '{Enter}'],
  ['{ArrowDown}', '{ArrowRight}', '{ArrowRight}', '{Escape}', '{ArrowLeft}', '{ArrowDown}', '{Escape}', '{Escape}', '{Escape}', '{ArrowDown}', '{ArrowDown}', '{Escape}'],
]

const keyName = (k: string) =>
  ({ '{ArrowDown}': 'down', '{ArrowUp}': 'up', '{ArrowLeft}': 'left', '{ArrowRight}': 'right', '{Escape}': 'escape', '{Enter}': 'activate' })[k]!

const mount = (s: Spec, calls: string[]) => {
  render(
    <FilterMenu
      facets={s.facets.map((f) => ({ ...f, icon: null }) as Facet & { icon: null })}
      starred={s.starred}
      sort={s.sort && { ...s.sort, onChange: (id) => calls.push(`sort:${id}`) }}
      chips={s.chips.map((c) => ({
        key: c.key,
        label: c.label,
        remove: c.removable ? () => calls.push(`remove:${c.key}`) : undefined,
      }))}
      onToggle={(key, id) => calls.push(`toggle:${key}:${id}`)}
      onStarred={s.starred === undefined ? undefined : () => calls.push('starred')}
      onClear={() => calls.push('clear')}
    />,
  )
  return screen.getByRole('button', { name: /^Filters/ })
}

// Where focus is, in the native test's terms.
const spot = (s: Spec, trigger: HTMLElement) => {
  const el = document.activeElement as HTMLElement | null
  if (!el || el === document.body) return 'none'
  if (el === trigger) return 'button'
  if (el.dataset.facet) return `facet:${el.dataset.facet}`
  // An option in a facet's menu (a radio, or a checkbox in a multi facet) or the root's Starred
  const key = el.closest('[data-level]')?.getAttribute('data-level')
  if (key && key !== 'root' && el.hasAttribute('data-item')) {
    const level = el.closest('[data-level]')!
    const i = [...level.querySelectorAll('[data-item]')].indexOf(el)
    const options = key === 'sort' ? s.sort!.options : s.facets.find((f) => f.key === key)!.options
    return `option:${key}:${options[i].id}`
  }
  if (el.getAttribute('role') === 'menuitemcheckbox') return 'starred'
  if (el.getAttribute('role') === 'menuitem') return 'clear'
  return 'other'
}

const menuState = () => ({
  open: !!document.querySelector('[data-level="root"]'),
  sub: document.querySelector('[data-level]:not([data-level="root"])')?.getAttribute('data-level') ?? null,
})

test('filter controls goldens', async () => {
  const cases = []
  for (const s of specs) {
    // What shows, opened with the pointer.
    const user = userEvent.setup()
    const trigger = mount(s, [])
    const button = {
      name: trigger.getAttribute('aria-label'),
      badge: trigger.querySelector('span')?.textContent ?? null,
    }
    const chips = s.chips.map((c) => ({
      label: c.label,
      remove: screen.queryAllByRole('button', { name: `Remove ${c.label}` }).length
        ? `Remove ${c.label}`
        : null,
    }))
    const inlineClear = screen.queryAllByRole('button', { name: 'Clear all' }).length === 1
    await user.click(trigger)
    const root = document.querySelector('[data-level="root"]')!
    const rows = [...root.querySelectorAll<HTMLElement>('[data-item]')].map((el) => ({
      spot: el.dataset.facet
        ? `facet:${el.dataset.facet}`
        : el.getAttribute('role') === 'menuitemcheckbox'
          ? 'starred'
          : 'clear',
      label: (el.querySelector('span.flex-col')?.firstChild?.textContent ?? el.textContent)!.trim(),
      value: el.querySelector('span.text-muted')?.textContent ?? null,
      disabled: (el as HTMLButtonElement).disabled,
      checked: el.hasAttribute('aria-checked') ? el.getAttribute('aria-checked') === 'true' : null,
    }))
    const subs: Record<string, unknown> = {}
    for (const el of root.querySelectorAll<HTMLElement>('[data-facet]')) {
      const key = el.dataset.facet!
      // A plain click: the pointer's hover would open it first, and the click then close it.
      fireEvent.click(el)
      const level = document.querySelector(`[data-level="${key}"]`)!
      subs[key] = {
        name: level.getAttribute('aria-label'),
        heading: level.querySelector('p')?.textContent ?? null,
        options: [...level.querySelectorAll('[data-item]')].map((o) => ({
          label: o.textContent,
          checked: o.getAttribute('aria-checked') === 'true',
        })),
      }
      fireEvent.click(el)
    }
    cleanup()

    // Key sequences from the focused button.
    const keys = []
    for (const seq of sequences) {
      const calls: string[] = []
      const kb = userEvent.setup()
      const t = mount(s, calls)
      t.focus()
      const steps = []
      for (const k of seq) {
        calls.length = 0
        await kb.keyboard(k)
        steps.push({ key: keyName(k), ...menuState(), focus: spot(s, t), calls: [...calls] })
      }
      keys.push(steps)
      cleanup()
    }
    cases.push({ ...s, button, chips: s.chips, chipsShown: chips, inlineClear, rows, subs, keys })
  }
  out('filter-controls.json', { cases })
})
