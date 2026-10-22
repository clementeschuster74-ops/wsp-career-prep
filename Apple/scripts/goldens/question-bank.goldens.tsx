import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { act, cleanup, fireEvent, render } from '@testing-library/react'
import { test } from 'vitest'
import { ROLES, type Chapter } from '@/data/curriculum'
import { conceptsOf } from '@/data/focus'
import { resetProgress, saveMine, toggleStar, toggleTag } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { setRole } from '@/lib/role'
import { QuestionBank } from '@/components/questions/QuestionBank'

// Real outputs of src/components/questions/QuestionBank.tsx's list views (Apple/docs/questions-spec.md
// §3-4): for each address and set of marks, the selected view tab, the topic chips with their counts,
// every question shown in order (page size 500, plus the pager's total), the search headings, the
// empty message and its buttons, the filter chips, the search box's name, My questions' count line,
// and the address each control goes to (the view tabs, a topic, All topics, the first row's Open,
// typing and clearing a search, the empty state's buttons). Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/question-bank.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

globalThis.ResizeObserver ??= class {
  observe() {}
  unobserve() {}
  disconnect() {}
} as unknown as typeof ResizeObserver
window.scrollTo = () => {}
Element.prototype.scrollIntoView = () => {}

const id = (number: string) => questionByNumber(number)!.id
const here = () => window.location.pathname + window.location.search

type Setup = {
  role?: string
  starred?: string[]
  tags?: [string, 'mastered' | 'weak'][]
  mine?: { q: string; topic?: Chapter; difficulty: 'easy' | 'medium' | 'hard' }[]
}
type Case = { name: string; url: string; setup?: Setup }

const accConcept = conceptsOf(questionByNumber('ACC-5')!)[0]
const marks: Setup = {
  starred: ['ACC-6', 'ACC-12', 'VAL-1'],
  tags: [['ACC-6', 'weak'], ['ACC-9', 'mastered'], ['VAL-3', 'mastered']],
}
const mine: Setup['mine'] = [
  { q: 'Value a bank', topic: 'Valuation', difficulty: 'hard' },
  { q: 'Why banking?', difficulty: 'easy' },
  { q: 'Walk me through NOLs', topic: 'Accounting', difficulty: 'medium' },
]
const cases: Case[] = [
  // A bare /questions and an old list=drills link are All questions (the link's topic is kept); an
  // old list=yours link is All questions on the two frequencies Your list was (always and often asked).
  { name: 'all questions, bare', url: '/questions' },
  { name: 'old drills link, a category', url: '/questions?list=drills&topic=valuation' },
  { name: 'old drills link, bare', url: '/questions?list=drills' },
  { name: 'all questions, bare, another role', url: '/questions', setup: { role: ROLES[1] } },
  { name: 'old your list link', url: '/questions?list=yours&topic=valuation' },
  { name: 'old your list link, bare', url: '/questions?list=yours' },
  {
    name: 'always and often asked, sort',
    url: '/questions?topic=valuation&tier=always,usually&sort=difficulty-desc',
  },
  { name: 'always and often asked, search', url: '/questions?tier=always,usually&q=goodwill' },
  { name: 'always and often asked, empty search with a filter', url: '/questions?topic=valuation&tier=always,usually&q=zz&difficulty=hard' },
  { name: 'always and often asked, nothing starred', url: '/questions?tier=always,usually&starred=1' },
  { name: 'always and often asked, starred', url: '/questions?tier=always,usually&starred=1', setup: marks },
  { name: 'rarely asked', url: '/questions?topic=accounting&tier=sometimes' },
  { name: 'a low-priority role, least asked first', url: '/questions?topic=accounting&sort=asked-asc', setup: { role: ROLES[5] } },
  { name: 'all questions', url: '/questions?topic=accounting' },
  { name: 'all questions, show what is never asked', url: '/questions?topic=accounting&outside=1' },
  { name: 'all questions, hidden for a low-priority role', url: '/questions?topic=valuation', setup: { role: ROLES[5] } },
  { name: 'all questions, shown for a low-priority role', url: '/questions?topic=valuation&outside=1', setup: { role: ROLES[5] } },
  { name: 'all questions, search with hidden matches', url: '/questions?topic=valuation&q=wacc', setup: { role: ROLES[5] } },
  { name: 'all questions, several options in a facet', url: '/questions?topic=valuation&difficulty=easy,hard&tier=always,sometimes&score=none,shaky' },
  { name: 'all questions, number desc', url: '/questions?topic=lbo&sort=number-desc' },
  { name: 'all questions, search', url: '/questions?topic=valuation&q=enterprise+value' },
  { name: 'all questions, search elsewhere', url: '/questions?topic=brainteasers&q=wacc' },
  { name: 'all questions, empty search', url: '/questions?topic=accounting&q=zzqx' },
  { name: 'all questions, nothing tagged', url: '/questions?topic=accounting&tag=mastered,weak' },
  { name: 'all questions, tags', url: '/questions?topic=accounting&tag=weak,mastered', setup: marks },
  // Scores are bands now: shaky, almost, nailed (an old 0-4 or 5-7 link reads as shaky)
  { name: 'all questions, empty filters', url: '/questions?topic=lbo&score=shaky&difficulty=easy&tier=usually' },
  { name: 'all questions, an old score link', url: '/questions?topic=lbo&score=0-4' },
  { name: 'all questions, concept', url: `/questions?topic=accounting&concept=${accConcept}` },
  { name: 'all questions, own questions', url: '/questions?topic=valuation', setup: { mine } },
  { name: 'all questions, own in search', url: '/questions?topic=accounting&q=bank', setup: { mine } },
  { name: 'my questions', url: '/questions?list=mine', setup: { mine } },
  { name: 'my questions, empty', url: '/questions?list=mine' },
]

const text = (el: Element | null | undefined) => el?.textContent ?? null

test('question bank goldens', async () => {
  const results = []
  for (const c of cases) {
    resetProgress()
    localStorage.clear()
    localStorage.setItem('question-page-size', '500')
    setRole((c.setup?.role ?? ROLES[0]) as (typeof ROLES)[number])
    for (const n of c.setup?.starred ?? []) toggleStar(id(n))
    for (const [n, tag] of c.setup?.tags ?? []) toggleTag(id(n), tag)
    for (const m of c.setup?.mine ?? []) await saveMine({ ...m, a: 'An answer.', keyPoints: [] })
    const progress = JSON.parse(localStorage.getItem('question-progress') ?? '{}')

    // Renders the case's address fresh; `act_` (if any) runs on it and the address it leads to is kept.
    const view = (act_?: (root: HTMLElement) => void) => {
      cleanup()
      window.history.replaceState(null, '', c.url)
      const { container } = render(<QuestionBank onOpenLesson={() => {}} />)
      if (!act_) return { container, to: null }
      act(() => act_(container))
      return { container, to: here() }
    }
    const { container } = view()
    const q = (sel: string) => [...container.querySelectorAll(sel)]
    const tabs = q('[role=tablist][aria-label=Questions] [role=tab]')
    const tabLabel = (t: Element) => text(t.querySelector('span')) ?? text(t)
    const topics = q('[role=tablist][aria-label=Topic] [role=tab]').map((t) => ({
      label: t.childNodes[0].textContent,
      count: t.querySelector('span') ? Number(text(t.querySelector('span'))) : null,
      selected: t.getAttribute('aria-selected') === 'true',
    }))
    const rows = q('button[aria-label^="Open question "]').map((b) =>
      b.getAttribute('aria-label')!.slice('Open question '.length),
    )
    const range = text(container.querySelector('nav[aria-label=Pages] > span'))
    const total = range ? Number(range.split(' of ')[1].replace(/,/g, '')) : rows.length
    const sections = q('section[aria-label]').map((s) => ({
      chapter: s.getAttribute('aria-label'),
      heading: text(s.querySelector('h2')),
      count: text(s.querySelector('h2 + span')),
      noMatches: q('p').some((p) => s.contains(p) && p.textContent?.startsWith('No matches in ')),
      alsoIn: q('p').some((p) => s.contains(p) && p.textContent === 'Also in other topics'),
    }))
    const emptyP = q('p.text-center').find((p) => p.childNodes[0]?.textContent?.startsWith('No '))
    const empty = emptyP
      ? {
          text: emptyP.childNodes[0].textContent,
          buttons: [...emptyP.querySelectorAll('button')].map((b) => b.textContent),
        }
      : null
    const chips = q('button[aria-label^="Remove "]').map((b) => b.getAttribute('aria-label')!.slice(7))
    const search = container.querySelector('input[type=search]')?.getAttribute('aria-label') ?? null
    const note = q('p').find((p) => /outside your role/.test(p.textContent ?? ''))
    const outsideNote = note
      ? {
          text: [...note.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('').trim(),
          button: note.querySelector('button')?.textContent ?? null,
        }
      : null
    const tagged = q('ul.question-list > li')
      .filter((li) => li.textContent?.includes('Not asked for '))
      .map((li) => li.querySelector('button[aria-label^="Open question "]')!.getAttribute('aria-label')!.slice('Open question '.length))
    const mineLine = q('p').find((p) => p.textContent?.includes('private to you'))?.textContent ?? null
    const mineEmpty = q('h2').find((h) => h.textContent === 'No questions of your own yet') ? true : false

    const leads: Record<string, string | null> = {}
    tabs.forEach((_, i) => {
      leads[`tab:${tabLabel(tabs[i])}`] = view((root) =>
        fireEvent.click(root.querySelectorAll('[role=tablist][aria-label=Questions] [role=tab]')[i]),
      ).to
    })
    if (rows.length)
      leads.open = view((root) => fireEvent.click(root.querySelector('button[aria-label^="Open question "]')!)).to
    if (topics.length > 1) {
      leads.topic = view((root) =>
        fireEvent.click(root.querySelectorAll('[role=tablist][aria-label=Topic] [role=tab]')[1]),
      ).to
      const all = topics.findIndex((t) => t.label === 'All topics')
      if (all >= 0)
        leads.allTopics = view((root) =>
          fireEvent.click(root.querySelectorAll('[role=tablist][aria-label=Topic] [role=tab]')[all]),
        ).to
    }
    if (search) {
      // Typing a search, then clearing it, on the same page (the remembered topic lives in a ref).
      cleanup()
      window.history.replaceState(null, '', c.url)
      const { container: root } = render(<QuestionBank onOpenLesson={() => {}} />)
      const input = () => root.querySelector('input[type=search]')!
      act(() => void fireEvent.change(input(), { target: { value: 'cash' } }))
      leads.type = here()
      act(() => void fireEvent.change(input(), { target: { value: '' } }))
      leads.clear = here()
    }
    if (note?.querySelector('button'))
      leads.outside = view((root) => {
        const n = [...root.querySelectorAll('p')].find((p) => /outside your role/.test(p.textContent ?? ''))
        fireEvent.click(n!.querySelector('button')!)
      }).to!
    for (const label of empty?.buttons ?? [])
      leads[`empty:${label}`] = view((root) =>
        fireEvent.click([...root.querySelectorAll('p.text-center button')].find((b) => b.textContent === label)!),
      ).to

    results.push({
      name: c.name,
      url: c.url,
      role: c.setup?.role ?? ROLES[0],
      progress,
      tab: tabs.filter((t) => t.getAttribute('aria-selected') === 'true').map(tabLabel)[0] ?? null,
      topics,
      rows,
      total,
      sections,
      empty,
      chips,
      search,
      mineLine,
      mineEmpty,
      outsideNote,
      tagged,
      leads,
    })
    cleanup()
  }
  out('question-bank.json', { cases: results })
}, 300_000)
