import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { test } from 'vitest'
import { Welcome } from '@/components/Welcome'
import { ROLES } from '@/data/curriculum'
import { setLearner } from '@/lib/learner'
import { setRole } from '@/lib/role'

// Real output of src/components/Welcome.tsx for the native parity test
// (Apple/Tests/WelcomeViewTests.swift): which addresses get the welcome, who counts as new (and
// whether a return asks for the role first), the greeting for a range of names (its text, whether
// it steps down, the part kept on one line with the full stop) and the finish's line for each
// role and a few interview dates. Rendered in UTC. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/welcome.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data, null, 1) + '\n')

const open = (path = '/') => {
  window.history.replaceState(null, '', path)
  return render(
    <Welcome>
      <p>In the app</p>
    </Welcome>,
  )
}
const inApp = () => screen.queryByText('In the app') !== null
const heading = () => screen.queryByRole('heading', { level: 1 })?.textContent ?? null
const reset = () => {
  cleanup()
  localStorage.clear()
  sessionStorage.clear()
}

test('welcome goldens', () => {
  // Which addresses get the welcome (a returning student, nothing seen this tab).
  const due = [
    '/',
    '/progress',
    '/progress?',
    '/progress?plan',
    '/progress/test',
    '/report-card',
    '/?x=1',
    '/questions',
    '/questions/ACC-1',
    '/coach',
  ].map((path) => {
    reset()
    setLearner({ name: 'Clemente', declined: false })
    setRole('Investment Banking')
    open(path)
    return { path, due: !inApp() }
  })

  // Who is new: what's saved before the first landing.
  const KEYS = ['question-progress', 'goals', 'role'] as const
  const people = [
    { name: '', declined: false },
    { name: 'Sam', declined: false },
    { name: '', declined: true },
  ]
  const isNew = []
  for (const learner of people)
    for (let mask = 0; mask < 8; mask++) {
      reset()
      setLearner(learner)
      localStorage.clear()
      const saved = KEYS.filter((_, i) => mask & (1 << i))
      for (const key of saved) localStorage.setItem(key, key === 'role' ? 'Private Equity' : '{}')
      open()
      const h = heading()
      isNew.push({
        ...learner,
        saved,
        isNew: h === 'Welcome to Wall Street Prep Interview Prep.',
        asksRole: h === 'What are you preparing for?',
      })
    }

  // The greeting for each name: the text, the step down, and what stays with the full stop.
  const names = [
    '',
    'A',
    'Clemente',
    'Ana Ruiz',
    'Abcdefghijkl',
    'Abcdefghijklm',
    'Bartholomewwwwwwwwwwwwww',
    'José',
    'José',
    'Zoë 👋🏽',
    '👩‍👩‍👧',
    'Mary Ann',
  ]
  const greetings = names.map((name) => {
    reset()
    setLearner({ name, declined: !name })
    setRole('Investment Banking')
    open()
    const h = screen.getByRole('heading', { level: 1 })
    return {
      name,
      text: h.textContent,
      long: h.className.includes('clamp(40px'),
      kept: h.querySelector('.whitespace-nowrap')?.textContent ?? null,
    }
  })

  // The finish for each role and a few dates, walked through setup.
  const dates = ['2099-11-20', '2030-01-01', '2028-02-29', '2031-12-31', null]
  const done = []
  for (const role of ROLES)
    for (const date of dates) {
      reset()
      setLearner({ name: '', declined: false })
      open()
      fireEvent.click(screen.getByRole('button', { name: /Get started/ }))
      fireEvent.change(screen.getByRole('textbox'), { target: { value: '  Mary   Ann ' } })
      fireEvent.click(screen.getByRole('button', { name: 'Continue' }))
      fireEvent.click(screen.getByRole('radio', { name: role }))
      fireEvent.click(screen.getByRole('button', { name: 'Continue' }))
      if (date) {
        fireEvent.change(screen.getByLabelText('When is your interview?'), { target: { value: date } })
        fireEvent.click(screen.getByRole('button', { name: 'Continue' }))
      } else {
        fireEvent.click(screen.getByRole('button', { name: 'Not sure yet' }))
      }
      const h = screen.getByRole('heading', { level: 1 })
      done.push({
        role,
        date,
        heading: h.textContent,
        line: h.nextElementSibling?.textContent ?? null,
        learner: JSON.parse(localStorage.getItem('learner')!),
        goals: JSON.parse(localStorage.getItem('goals')!),
      })
    }

  reset()
  out('welcome.json', { due, isNew, greetings, done })
})
