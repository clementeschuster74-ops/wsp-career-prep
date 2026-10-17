import type { Milestone, MilestoneGroup } from './behavioral'
import { lastScore, type DrillRecord } from './progress'
import { bandLabel, bandOf } from './questionMeta'
import type { QuestionInfo as Question } from './questionIndex'
import { GOAL_AVERAGE, TOP, type Readiness } from './readiness'

// The path to ready (from Scott's version, docs/unified-version-plan.md N2): a role's readiness
// laid out as five stages in a suggested order. Nothing new is measured: the stages split the
// readiness rule exactly, so every stage done is ready.
//   1. Your Story          the always-asked behavioral questions, and "Why [role]?" (Behavioral)
//   2. Core Technicals     every always-asked question drilled, none Shaky (Technical)
//   3. Depth               90% of the often-asked ones drilled, the average near Nailed It (Technical)
//   4. Behavioral Stories  the four stories and the role's signature piece (Behavioral)
//   5. Mock Interviews     three mocks passed: behavioral, technical, final round (Behavioral)
// The order is a suggestion: any stage can be worked on, and "you are here" is the first one not
// done. Results show as bands, never numbers (N7).

export const STAGE_IDS = ['story', 'core', 'depth', 'stories', 'mocks'] as const
export type StageId = (typeof STAGE_IDS)[number]

export type Stage = {
  id: StageId
  name: string
  // What it takes, in a few words.
  about: string
  done: boolean
  // How far along, 0 to 1.
  fill: number
  // Where it stands ("12 of 26 drilled").
  status: string
}

const drilled = (x: Question, drills: Record<string, DrillRecord>) =>
  lastScore(drills[x.id]) !== undefined
const shaky = (x: Question, drills: Record<string, DrillRecord>) =>
  bandOf(lastScore(drills[x.id])) === 'shaky'

export function stages(r: Readiness, drills: Record<string, DrillRecord>): Stage[] {
  const group = (g: MilestoneGroup) => r.behavioral.milestones.filter((b) => b.group === g)
  const count = (ms: Milestone[]) => ms.filter((b) => b.done).length
  const always = r.card.topics.flatMap((t) => t.always)
  const usually = r.card.topics.flatMap((t) => t.usually)

  const story = group('story')
  const stories = [...group('stories'), ...group('piece')]
  const piece = group('piece')[0]
  const mocks = group('mock')

  const alwaysDrilled = always.filter((x) => drilled(x, drills)).length
  const alwaysShaky = always.filter((x) => shaky(x, drills)).length
  const solid = alwaysDrilled - alwaysShaky

  const needed = Math.ceil(TOP.usually * usually.length)
  const usuallyDrilled = usually.filter((x) => drilled(x, drills)).length
  const { strength } = r.technical
  const depthParts = [
    needed ? Math.min(usuallyDrilled, needed) / needed : 1,
    usually.length ? Math.min(1, (strength ?? 0) / GOAL_AVERAGE) : 1,
  ]
  const fill = (have: number, of: number) => (of ? have / of : 1)
  const of = (have: number, need: number, what: string) => `${have} of ${need} ${what}`
  return [
    {
      id: 'story',
      name: 'Your Story',
      about: `Nail the ${story.length} behavioral questions every interview asks`,
      done: count(story) === story.length,
      fill: fill(count(story), story.length),
      status: of(count(story), story.length, 'done'),
    },
    {
      id: 'core',
      name: 'Core Technicals',
      about: `Drill all ${always.length} always-asked questions, none left Shaky`,
      done: solid === always.length,
      fill: fill(solid, always.length),
      status:
        of(alwaysDrilled, always.length, 'drilled') +
        (alwaysShaky ? ` · ${alwaysShaky} Shaky` : ''),
    },
    {
      id: 'depth',
      name: 'Depth',
      about: `Drill ${needed} of the ${usually.length} often-asked questions, averaging near Nailed It`,
      done: usuallyDrilled >= needed && (strength ?? 0) >= GOAL_AVERAGE,
      fill: depthParts.reduce((a, b) => a + b, 0) / depthParts.length,
      status:
        of(Math.min(usuallyDrilled, needed), needed, 'drilled') +
        (strength === null ? '' : ` · average ${bandLabel(strength)}`),
    },
    {
      id: 'stories',
      name: 'Behavioral Stories',
      about: `Nail your 4 stories and ${piece.name.replace(/^A /, 'a ')}`,
      done: count(stories) === stories.length,
      fill: fill(count(stories), stories.length),
      status: of(count(stories), stories.length, 'done'),
    },
    {
      id: 'mocks',
      name: 'Mock Interviews',
      about: 'Pass three, 75% Almost There or better: behavioral, technical, final round',
      done: count(mocks) === mocks.length,
      fill: fill(count(mocks), mocks.length),
      status: of(count(mocks), mocks.length, 'passed'),
    },
  ]
}

// The stage to work on now: the first one not done, or none once ready.
export const currentStage = (xs: Stage[]) => xs.find((s) => !s.done) ?? null
