import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { act, cleanup, render } from '@testing-library/react'
import { test, vi } from 'vitest'
import { CHAPTERS, ROLES, type Chapter } from '@/data/curriculum'
import { conceptsOf } from '@/data/focus'
import { resetProgress, saveMine, saveSet, toggleStar, toggleTag } from '@/data/progress'
import { questionByNumber, type Question } from '@/data/questions'
import { yourList } from '@/data/relevance'
import { setRole } from '@/lib/role'

// Real outputs of src/components/questions/QuestionBank.tsx choosing what the question page walks
// (Apple/docs/questions-spec.md §6.1): for each address and set of marks, the props it hands
// QuestionDetail (the list, the open question's index, the Browsing line, the topic, Show all) and
// the address each of the page's ways out navigates to (Next, Back, the topic crumb, a question
// picked from another topic in Contents, Show all, removing a filter). QuestionDetail is replaced
// by a stub that records its props; everything else is the web's own code. Never edit the JSON by
// hand:
//   npx vitest run --config Apple/scripts/goldens/question-walk.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

// QuestionDetail's props: the list it steps through and, from All questions, a Sets tab or My
// questions, `bank` (the Browsing line and the ways out); from a sealed drill, `sealed` instead.
type Props = {
  list: Question[]
  index: number
  bank?: {
    browsing: { scope: string; filters: { key: string; label: string; remove?: () => void }[]; controls?: unknown }
    topic: string
    listFor: (topic: Chapter) => Question[]
    onSwitch: (topic: Chapter, question: Question) => void
    onShowAll?: () => void
    onBack: () => void
    onTopic: () => void
  }
  sealed?: { name: string; back: string; run: { numbers: string[] }; onBack: () => void; onFinish: () => void }
  chapterOf: (q: Question) => string
  onGo: (index: number) => void
}
const seen: { props: Props | null } = { props: null }
vi.mock('@/components/questions/QuestionDetail', () => ({
  QuestionDetail: (props: Props) => {
    seen.props = props
    return null
  },
}))
const { QuestionBank } = await import('@/components/questions/QuestionBank')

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
  // Own questions, saved in order (MY-1, MY-2, …).
  mine?: { q: string; topic?: Chapter; difficulty: 'easy' | 'medium' | 'hard' }[]
  // A set of these numbers ("MY-n" resolves to the own question); its id replaces {set} in the url.
  set?: { name: string; numbers: string[] }
}
type Case = { name: string; url: string; setup?: Setup }

// A question in Accounting's often-asked set, which a Depth drill must open on
const depthFirst = yourList(ROLES[0]).find((t) => t.topic === 'Accounting')!.usually[0].number
const accConcept = conceptsOf(questionByNumber('ACC-5')!)[0]
const cases: Case[] = [
  { name: 'topic, bare link', url: '/questions/ACC-5' },
  // An old list=yours link is All questions on the two frequencies Your list was
  { name: 'old your list link', url: '/questions/ACC-5?list=yours' },
  { name: 'always and often asked', url: '/questions/VAL-3?topic=valuation&tier=always,usually' },
  { name: 'always and often asked, search', url: '/questions/ACC-5?tier=always,usually&q=balance+sheet' },
  {
    name: 'always asked, topic, sort',
    url: '/questions/ACC-5?topic=accounting&tier=always&sort=difficulty-desc',
  },
  {
    name: 'topic filters keep the open question',
    url: '/questions/ACC-5?topic=accounting&difficulty=hard&tag=weak,mastered&starred=1',
    setup: { starred: ['ACC-6', 'ACC-7'], tags: [['ACC-6', 'weak'], ['ACC-9', 'mastered']] },
  },
  {
    name: 'topic, starred, open question starred',
    url: '/questions/ACC-6?topic=accounting&starred=1',
    setup: { starred: ['ACC-6', 'ACC-12', 'VAL-1'] },
  },
  { name: 'topic, score none', url: '/questions/VAL-2?topic=valuation&score=none&sort=number-desc' },
  { name: 'topic, score shaky', url: '/questions/VAL-2?topic=valuation&score=shaky' },
  { name: 'concept', url: `/questions/ACC-5?topic=accounting&concept=${accConcept}` },
  { name: 'rarely asked', url: '/questions/ACC-5?topic=accounting&tier=sometimes' },
  { name: 'what is never asked, shown', url: '/questions/ACC-5?topic=accounting&outside=1' },
  { name: 'another role', url: '/questions/LBO-4?topic=lbo&tier=always,usually', setup: { role: ROLES[1] } },
  { name: 'another role, a topic it ranks low', url: '/questions/BT-2', setup: { role: ROLES[5] } },
  {
    name: 'set',
    url: '/questions/ACC-5?list=set&set={set}',
    setup: {
      mine: [{ q: 'Value a bank', topic: 'Valuation', difficulty: 'hard' }],
      set: { name: 'Before Friday', numbers: ['VAL-2', 'ACC-5', 'MY-1', 'BT-1'] },
    },
  },
  {
    name: 'set the question left',
    url: '/questions/ACC-7?list=set&set={set}&topic=accounting',
    setup: { set: { name: 'Short', numbers: ['VAL-2', 'ACC-5'] } },
  },
  {
    name: 'my questions',
    url: '/questions/MY-2?list=mine',
    setup: {
      mine: [
        { q: 'Value a bank', topic: 'Valuation', difficulty: 'hard' },
        { q: 'Why banking?', difficulty: 'easy' },
        { q: 'Walk me through NOLs', topic: 'Accounting', difficulty: 'medium' },
      ],
    },
  },
  {
    name: 'own question without a topic',
    url: '/questions/MY-2',
    setup: {
      mine: [
        { q: 'Value a bank', topic: 'Valuation', difficulty: 'hard' },
        { q: 'Why banking?', difficulty: 'easy' },
      ],
    },
  },
  {
    name: 'own question in its topic',
    url: '/questions/MY-1?topic=valuation&q=bank',
    setup: { mine: [{ q: 'Value a bank', topic: 'Valuation', difficulty: 'hard' }] },
  },
  { name: 'lower-case number', url: '/questions/acc-5?topic=accounting' },
  { name: 'question outside the linked topic', url: '/questions/ACC-5?topic=valuation' },
  // Sealed drills: just the set, in its frozen order, whatever filters the address carries
  { name: 'sealed core drill', url: '/questions/ACC-5?set=core:accounting&from=/home&drill=1' },
  { name: 'sealed depth drill', url: `/questions/${depthFirst}?set=depth:accounting&from=/home/path&drill=1` },
  { name: 'a question outside its sealed set', url: '/questions/ACC-5?set=depth:accounting&from=/home' },
  { name: 'sealed story drill', url: '/questions/BEH-2?set=story&from=/home&drill=1' },
  {
    name: 'sealed starred drill',
    url: '/questions/ACC-6?set=starred&from=/questions?topic=accounting',
    setup: { starred: ['ACC-6', 'ACC-12', 'VAL-1'] },
  },
]

const numbers = (xs: Question[]) => xs.map((x) => x.number)

test('question walk goldens', async () => {
  const results = []
  for (const c of cases) {
    resetProgress()
    localStorage.clear()
    setRole((c.setup?.role ?? ROLES[0]) as (typeof ROLES)[number])
    for (const n of c.setup?.starred ?? []) toggleStar(id(n))
    for (const [n, tag] of c.setup?.tags ?? []) toggleTag(id(n), tag)
    const own: string[] = []
    for (const m of c.setup?.mine ?? []) own.push((await saveMine({ ...m, a: 'An answer.', keyPoints: [] })).id)
    let url = c.url
    if (c.setup?.set) {
      const items = c.setup.set.numbers.map((n) => (n.startsWith('MY-') ? `my-${n.slice(3)}` : id(n)))
      url = url.replace('{set}', saveSet({ name: c.setup.set.name, items }).id)
    }
    const progress = JSON.parse(localStorage.getItem('question-progress') ?? '{}')

    window.history.replaceState(null, '', url)
    seen.props = null
    render(<QuestionBank onOpenLesson={() => {}} />)
    const p = seen.props as Props | null
    if (!p) throw new Error(`${c.name}: no question page`)
    // Each way out, from the address the case opened, with no "came from the list" mark.
    const leads = (act_: () => void) => {
      window.history.replaceState(null, '', url)
      act(act_)
      const to = here()
      window.history.replaceState(null, '', url)
      return to
    }
    const next = p.index + 1 < p.list.length ? p.index + 1 : p.index
    const b = p.bank
    const other = b?.listFor('Valuation') ?? []
    results.push({
      name: c.name,
      url,
      role: c.setup?.role ?? ROLES[0],
      progress,
      list: numbers(p.list),
      index: p.index,
      // From a bank list: the Browsing line and the ways out; from a sealed drill, its name, where
      // Back goes ("Back to Home") and the frozen run.
      scope: b?.browsing.scope ?? null,
      filters: b?.browsing.filters.map((f) => ({ key: f.key, label: f.label, removable: !!f.remove })) ?? null,
      controls: !!b?.browsing.controls,
      topic: b?.topic ?? null,
      showAll: !!b?.onShowAll,
      sealed: p.sealed ? { name: p.sealed.name, back: p.sealed.back, run: p.sealed.run.numbers } : null,
      chapterOf: p.list.map(p.chapterOf),
      listFor: b
        ? Object.fromEntries(
            (['Accounting', 'Valuation', 'Brainteasers'] as Chapter[]).map((t) => [t, numbers(b.listFor(t))]),
          )
        : null,
      urls: {
        go: p.index >= 0 ? leads(() => p.onGo(next)) : null,
        back: leads(b ? b.onBack : p.sealed!.onBack),
        finish: p.sealed ? leads(p.sealed.onFinish) : null,
        topic: b ? leads(b.onTopic) : null,
        switch: b && other.length ? leads(() => b.onSwitch('Valuation', other[0])) : null,
        showAll: b?.onShowAll ? leads(b.onShowAll) : null,
        remove: b?.browsing.filters.map((f) => (f.remove ? leads(f.remove) : null)) ?? null,
      },
      own,
    })
    cleanup()
  }
  out('question-walk.json', { chapters: CHAPTERS, cases: results })
}, 120_000)
