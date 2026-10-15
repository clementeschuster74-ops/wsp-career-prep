import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { CHAPTERS, CURRICULA } from '@/data/curriculum'
import { isAIPage, type Page } from '@/data/nav'
import { goToPage, forgetPlaces, rememberPlace } from '@/lib/lastPlace'
import { navigate } from '@/lib/router'
import { PAGE_PATH, pageOf } from '@/lib/routes'

// Real outputs of src/lib/lastPlace.ts, driven the way App.tsx drives it, for the native parity
// test (Apple/Tests/LastPlaceTests.swift). Each step either opens an address (a link, or a screen
// the student moved to) or clicks a sidebar item; after a click the golden holds the address the
// web landed on. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/last-place.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

type Step = { open: string } | { click: Page }

const here = () => window.location.pathname + window.location.search
// App.tsx: rememberPlace runs on every address change.
const go = (to: string) => {
  navigate(to)
  rememberPlace(window.location.pathname, window.location.search.slice(1))
}
// App.tsx's sidebar: AI Coach always opens its start screen; the others use goToPage.
const click = (p: Page) => {
  const page = pageOf(window.location.pathname)
  const from = isAIPage(page)
    ? 'coaching'
    : page === 'paper-lbo' || page === 'practice-tools'
      ? 'question-bank'
      : page
  if (p === 'coaching') navigate(PAGE_PATH.coach)
  else goToPage(p, from)
  rememberPlace(window.location.pathname, window.location.search.slice(1))
}

test('lastPlace goldens', () => {
  window.scrollTo = () => {}
  const lesson = CURRICULA[CHAPTERS[0]][0].lessons[0].id
  const scenarios: Step[][] = [
    // App.test.tsx's: leave a question for AI Coach, come back, then click Questions again.
    [{ open: '/questions/ACC-2' }, { click: 'coaching' }, { click: 'question-bank' }, { click: 'question-bank' }],
    // A running drill isn't reopened; the list the question steps through is.
    [{ open: '/questions/ACC-2?topic=accounting&drill=1' }, { click: 'report-card' }, { click: 'question-bank' }],
    // A filtered list comes back as it was; clicking Questions on it goes to the top level.
    [{ open: '/questions?topic=valuation&difficulty=hard' }, { click: 'report-card' }, { click: 'question-bank' }, { click: 'question-bank' }],
    // Paper LBO is where Questions was left.
    [{ open: '/questions/ACC-2' }, { open: '/paper-lbo' }, { click: 'report-card' }, { click: 'question-bank' }],
    // Progress remembers its placement test; clicking Progress on it goes to the top level.
    [{ open: '/progress/test' }, { click: 'question-bank' }, { click: 'report-card' }, { click: 'report-card' }],
    // A study session or a mock is left for the start screen: AI Coach always opens there.
    [{ open: `/sessions/${lesson}` }, { click: 'question-bank' }, { click: 'coaching' }],
    [{ open: '/mock-interviews/new' }, { click: 'report-card' }, { click: 'coaching' }, { click: 'coaching' }],
    // Never visited: a section opens at its top level.
    [{ open: '/coach' }, { click: 'question-bank' }, { click: 'report-card' }],
  ]
  const results = scenarios.map((steps) => {
    forgetPlaces()
    window.history.replaceState(null, '', '/progress')
    return steps.map((step) => {
      if ('open' in step) {
        go(step.open)
        return { open: step.open }
      }
      click(step.click)
      return { click: step.click, landed: here() }
    })
  })
  out('last-place.json', results)
})
