import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { cleanup, render } from '@testing-library/react'
import { test } from 'vitest'
import { ROLES, chaptersFor } from '@/data/curriculum'
import { setQuestions } from '@/data/drillOrder'
import { recordDrill, resetProgress } from '@/data/progress'
import { questionByNumber } from '@/data/questions'
import { setRole } from '@/lib/role'
import { QuestionBank } from '@/components/questions/QuestionBank'

// Real outputs of src/components/questions/Drills.tsx (Apple/Tests/DrillsTests.swift): for a few
// progress states and roles, each category's heading, the words on its Core and Depth lines, the
// button on each (its accessibility name, its text and whether it is the primary one), Redo Shaky,
// how many primary buttons the page has, and an opened category's topics. Never edit the JSON by
// hand:
//   npx vitest run --config Apple/scripts/goldens/drills.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

globalThis.ResizeObserver ??= class {
  observe() {}
  unobserve() {}
  disconnect() {}
} as unknown as typeof ResizeObserver
window.scrollTo = () => {}
Element.prototype.scrollIntoView = () => {}

const shaky = (n: string) =>
  recordDrill(questionByNumber(n)!.id, { verdict: 'needs-work', points: ['missed', 'partial', 'missed'] })
const almost = (n: string) =>
  recordDrill(questionByNumber(n)!.id, { verdict: 'almost', points: ['hit', 'hit', 'partial', 'hit'] })
const nailed = (n: string) =>
  recordDrill(questionByNumber(n)!.id, { verdict: 'ready', points: ['hit', 'hit', 'hit', 'hit', 'hit', 'hit', 'hit', 'hit', 'hit', 'hit'] })

type Case = { name: string; url: string; role?: string; setup?: (role: string) => void }
const set = (role: string, topic: Parameters<typeof setQuestions>[1], tier: 'always' | 'usually') =>
  setQuestions(role as (typeof ROLES)[number], topic, tier).map((x) => x.number)
const cases: Case[] = [
  { name: 'nothing drilled', url: '/questions' },
  { name: 'another role', url: '/questions?list=drills', role: ROLES[1] },
  {
    name: 'some drilled, one shaky',
    url: '/questions?list=drills',
    setup: (role) => {
      const core = set(role, 'Accounting', 'always')
      shaky(core[1])
      almost(core[0])
    },
  },
  {
    name: 'first category core done, depth started',
    url: '/questions?list=drills',
    setup: (role) => {
      for (const n of set(role, 'Accounting', 'always')) nailed(n)
      almost(set(role, 'Accounting', 'usually')[0])
    },
  },
  {
    name: 'first category done, a shaky one in the second',
    url: '/questions?list=drills',
    setup: (role) => {
      for (const t of ['always', 'usually'] as const)
        for (const n of set(role, 'Accounting', t)) nailed(n)
      shaky(set(role, 'EV / Equity Value / Capital Structure', 'always')[0])
    },
  },
  {
    name: 'every set drilled, one shaky left',
    url: '/questions?list=drills',
    setup: (role) => {
      for (const topic of chaptersFor(role as (typeof ROLES)[number]))
        for (const t of ['always', 'usually'] as const) for (const n of set(role, topic, t)) nailed(n)
      shaky(set(role, 'Valuation', 'always')[0])
    },
  },
  {
    name: 'everything nailed, nothing to do',
    url: '/questions?list=drills',
    setup: (role) => {
      for (const topic of chaptersFor(role as (typeof ROLES)[number]))
        for (const t of ['always', 'usually'] as const) for (const n of set(role, topic, t)) nailed(n)
    },
  },
  { name: 'an opened category', url: '/questions?list=drills&topic=accounting' },
  {
    name: 'an opened category, another role',
    url: '/questions?list=drills&topic=valuation',
    role: ROLES[5],
  },
]

const words = (el: Element | null | undefined) => el?.textContent?.replace(/\s+/g, ' ').trim() ?? null

test('drills goldens', () => {
  const results = []
  for (const c of cases) {
    resetProgress()
    localStorage.clear()
    sessionStorage.clear()
    const role = c.role ?? ROLES[0]
    setRole(role as (typeof ROLES)[number])
    c.setup?.(role)
    const progress = JSON.parse(localStorage.getItem('question-progress') ?? '{}')
    cleanup()
    window.history.replaceState(null, '', c.url)
    const { container } = render(<QuestionBank onOpenLesson={() => {}} />)
    const button = (b: Element | null | undefined) =>
      b
        ? { label: b.getAttribute('aria-label'), text: words(b), primary: b.className.includes('bg-ink-strong') }
        : null
    const categories = [...container.querySelectorAll('ul[aria-label=Categories] > li')].map((li) => {
      const lines = [...li.querySelectorAll('p')].filter((p) => /^(Core|Depth)\b/.test(p.textContent ?? ''))
      const buttons = [...li.querySelectorAll('button[aria-label]')]
      const topicsRegion = li.querySelector('section[aria-label^="Study by topic"]')
      return {
        heading: words(li.querySelector('h2')),
        title: li.querySelector('h2')?.getAttribute('title') ?? null,
        lines: lines.map((p) => words(p)),
        sets: lines.map((p) => button(buttons.find((b) => new RegExp(`^(Start|Continue|Review) ${p.textContent!.startsWith('Core') ? 'Core' : 'Depth'} `).test(b.getAttribute('aria-label')!)))),
        redo: button(buttons.find((b) => b.getAttribute('aria-label')?.startsWith('Redo Shaky'))),
        open: li.hasAttribute('data-open'),
        topics: topicsRegion
          ? [...topicsRegion.querySelectorAll(':scope > ul > li')].map((t) => ({
              title: words(t.querySelector('h3')),
              concepts: words(t.querySelector('p')),
              study: button([...t.querySelectorAll('button[aria-label]')].find((b) => /^(Study|Review) /.test(b.getAttribute('aria-label')!))),
              more: t.querySelector('button[aria-label^="More for "]')?.getAttribute('aria-label') ?? null,
            }))
          : null,
        fold: topicsRegion ? words([...topicsRegion.querySelectorAll('button[aria-expanded]')].find((b) => /^Less common/.test(b.textContent ?? ''))) : null,
      }
    })
    results.push({
      name: c.name,
      url: c.url,
      role,
      progress,
      categories,
      primaries: [...container.querySelectorAll('button')].filter((b) => b.className.includes('bg-ink-strong')).length,
    })
    cleanup()
  }
  out('drills.json', { cases: results })
}, 120_000)
