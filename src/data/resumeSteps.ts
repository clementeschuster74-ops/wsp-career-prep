import { PROGRAMS, STAGES, type Application } from './applications'
import { firmKey } from './firms'
import type { Step } from './nextStep'
import type { Goals } from '@/lib/goals'

// Home's resume row: where the resume could go next, best first by the rules, for the AI to pick
// from with the rest of the student model (data/nextStep, useRecommendedStep). Jobs being applied
// to come first (the soonest to close first), then banks they follow, then their interview's bank,
// and always, last, raising the resume's score. One per bank.

// Stages where the job is still being applied to, before an outcome.
const APPLYING = new Set<Application['stage']>([
  'interested',
  'applied',
  'online-test',
  'case-study',
  'hirevue',
  'phone',
  'video',
  'interview',
  'superday',
])

// "Nov 15"
const short = (date: string) => {
  const [y, m, d] = date.split('-').map(Number)
  return new Date(y, m - 1, d).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
}

export function resumeSteps(
  apps: readonly Application[],
  goals: Goals,
  to: string,
  today = new Date().toLocaleDateString('en-CA'),
): Step[] {
  const program = (a: Application) =>
    a.role || PROGRAMS.find((p) => p.id === a.program)?.label || ''
  const closes = (a: Application) =>
    a.closes && a.closes >= today ? ` · closes ${short(a.closes)}` : ''
  const soonest = (a: Application, b: Application) =>
    (a.closes && a.closes >= today ? a.closes : '9999').localeCompare(
      b.closes && b.closes >= today ? b.closes : '9999',
    )
  const tailor = (firm: string, detail: string): Step => ({
    id: `resume:${firmKey(firm)}`,
    title: `Tailor your resume for ${firm}`,
    detail,
    action: { label: 'Tailor', to },
  })
  const applying = apps
    .filter((a) => APPLYING.has(a.stage))
    .sort(soonest)
    .map((a) => tailor(a.firm, `${STAGES.find((s) => s.id === a.stage)?.label}${closes(a)}`))
  const followed = apps
    .filter((a) => a.starred && !APPLYING.has(a.stage))
    .sort(soonest)
    .map((a) => tailor(a.firm, `${program(a)}${closes(a)}`))
  const interview = goals.bank
    ? [
        tailor(
          goals.bank,
          goals.interviewDate ? `Your interview, ${short(goals.interviewDate)}` : 'Your interview',
        ),
      ]
    : []
  const steps = [...applying, ...followed, ...interview].filter(
    (s, i, all) => all.findIndex((x) => x.id === s.id) === i,
  )
  return [
    ...steps.slice(0, 8),
    {
      id: 'resume:score',
      title: 'Improve your resume score',
      detail: 'Scored out of 100 in Resume Builder',
      action: { label: 'Improve', to },
    },
  ]
}
