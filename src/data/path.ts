import { PASS, type Milestone, type MilestoneGroup, type MockKind } from './behavioral'
import { drillSetUrl, setUrl, tierStart } from './drillOrder'
import { lastScore, type DrillRecord } from './progress'
import { bandLabel, bandOf, type ScoreBand } from './questionMeta'
import { questionByNumber, type QuestionEntry as Question } from './questionIndex'
import { GOAL_AVERAGE, TOP, type Readiness } from './readiness'
import { PAGE_PATH } from '@/lib/routes'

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
  // The pass bar, in a few words; none for a stage whose steps say it all.
  about: string
  done: boolean
  // How far along, 0 to 1.
  fill: number
  // Where it stands ("12 of 26 drilled"), in words.
  status: string
  // The same count as numbers (the map's "64/117"), and how many of it are Shaky.
  have: number
  total: number
  shaky: number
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
      about: '',
      done: count(story) === story.length,
      fill: fill(count(story), story.length),
      status: of(count(story), story.length, 'done'),
      have: count(story),
      total: story.length,
      shaky: 0,
    },
    {
      id: 'core',
      name: 'Core Technicals',
      about: 'None left Shaky',
      done: solid === always.length,
      fill: fill(solid, always.length),
      status:
        of(alwaysDrilled, always.length, 'drilled') +
        (alwaysShaky ? ` · ${alwaysShaky} Shaky` : ''),
      have: alwaysDrilled,
      total: always.length,
      shaky: alwaysShaky,
    },
    {
      id: 'depth',
      name: 'Depth',
      about: 'Average near Nailed It',
      done: usuallyDrilled >= needed && (strength ?? 0) >= GOAL_AVERAGE,
      fill: depthParts.reduce((a, b) => a + b, 0) / depthParts.length,
      status:
        of(Math.min(usuallyDrilled, needed), needed, 'drilled') +
        (strength === null || !usuallyDrilled ? '' : ` · average ${bandLabel(strength)}`),
      have: Math.min(usuallyDrilled, needed),
      total: needed,
      shaky: 0,
    },
    {
      id: 'stories',
      name: 'Behavioral Stories',
      about: '',
      done: count(stories) === stories.length,
      fill: fill(count(stories), stories.length),
      status: of(count(stories), stories.length, 'done'),
      have: count(stories),
      total: stories.length,
      shaky: 0,
    },
    {
      id: 'mocks',
      name: 'Mock Interviews',
      about: 'Almost There or better',
      done: count(mocks) === mocks.length,
      fill: fill(count(mocks), mocks.length),
      status: of(count(mocks), mocks.length, 'passed'),
      have: count(mocks),
      total: mocks.length,
      shaky: 0,
    },
  ]
}

// The stage to work on now: the first one not done, or none once ready.
export const currentStage = (xs: Stage[]) => xs.find((s) => !s.done) ?? null

// Where the whole path stands, in words, by how many stages are done (Scott's, 2026-10-23).
const STANDING = [
  'Just getting started',
  'Off to a good start',
  'Building momentum',
  'Getting there',
  'Almost ready',
  'Interview ready',
]
export const standing = (xs: Stage[]) => STANDING[xs.filter((s) => s.done).length]

// An item on a stage's checklist: what it is, where it stands (`detail`, the checklist's right
// side), what's left to do on it in words (`task`, for Up next: "Redo your 3 Shaky questions"),
// where it opens, and whether it's done.
export type Item = {
  id: string
  title: string
  detail: string
  // A single question's band, shown as its icon where there's room for no words.
  band?: ScoreBand
  task: string
  to: string
  // The questions still to get right, by number: what a mock on it asks (Home's next step). None
  // for a mock interview.
  numbers: string[]
  done: boolean
}

// Everything a stage is made of, as a checklist that adds up to it, in the role's order:
//   Your Story          its questions
//   Core Technicals     a category each, its always-asked questions
//   Depth               a category each, its often-asked questions, then the average
//   Behavioral Stories  the four stories and the signature piece, a question each
//   Mock Interviews     the three mocks to pass (`mockTo` opens the one suggested for each kind)
// Each opens exactly what it counts, as a sealed drill that picks up where it left off and returns
// to `home`, the page it was opened from (Home, or Your path).
export function stageItems(
  stage: StageId,
  r: Readiness,
  drills: Record<string, DrillRecord>,
  mockTo: Partial<Record<MockKind, string>> = {},
  home: string = PAGE_PATH['report-card'],
): Item[] {
  const group = (g: MilestoneGroup) => r.behavioral.milestones.filter((m) => m.group === g)
  const band = (x: Question) => bandOf(lastScore(drills[x.id]))
  const qs = (k: number) => `${k} ${k === 1 ? 'question' : 'questions'}`
  const question = (m: Milestone): Item => {
    const score = lastScore(drills[questionByNumber(m.number!)?.id ?? ''])
    return {
      id: m.id,
      title: m.name,
      detail: bandLabel(score),
      band: bandOf(score),
      // Done once it's Nailed It
      task:
        score === undefined
          ? 'Answer it for the first time'
          : `Get it to Nailed It (last time: ${bandLabel(score)})`,
      to: drillSetUrl({ kind: m.group === 'story' ? 'story' : 'stories' }, m.number!, home),
      numbers: m.done ? [] : [m.number!],
      done: m.done,
    }
  }
  switch (stage) {
    case 'story':
      return group('story').map(question)
    case 'stories':
      return [...group('stories'), ...group('piece')].map(question)
    case 'core':
      return r.card.topics.flatMap(({ topic, always }) => {
        if (!always.length) return []
        const fresh = always.filter((x) => band(x) === 'none').length
        const shaky = always.filter((x) => band(x) === 'shaky').length
        const drilled = always.length - fresh
        return [
          {
            id: `core:${topic}`,
            title: topic,
            detail: `${drilled} of ${always.length}` + (shaky ? ` · ${shaky} Shaky` : ''),
            // Done once every one is drilled and none is Shaky
            task: !drilled
              ? `Drill its ${qs(always.length)}`
              : fresh
                ? `Drill the ${fresh} left` + (shaky ? `, then redo ${shaky} Shaky` : '')
                : `Redo your ${shaky} Shaky ${shaky === 1 ? 'question' : 'questions'}`,
            to: setUrl(topic, 'always', tierStart(always, drills).number, home),
            numbers: always
              .filter((x) => band(x) === 'none' || band(x) === 'shaky')
              .map((x) => x.number),
            done: !fresh && !shaky,
          },
        ]
      })
    case 'depth': {
      // The stage counts its questions across categories and averages them all, with the average
      // a row of its own. A category's row is done once it has its share drilled (or the stage has
      // enough overall) and its own average is near Nailed It (or the overall one is): so a Shaky
      // category isn't ticked while the average still holds you back, and every row done is the
      // stage done.
      const all = r.card.topics.flatMap((t) => t.usually)
      const enough =
        all.filter((x) => lastScore(drills[x.id]) !== undefined).length >=
        Math.ceil(TOP.usually * all.length)
      const { strength } = r.technical
      const strong = (strength ?? 0) >= GOAL_AVERAGE
      const rows = r.card.topics
        .filter((t) => t.usually.length)
        .map(({ topic, usually }) => {
          const scores = usually.map((x) => lastScore(drills[x.id])).filter((s) => s !== undefined)
          const needed = Math.ceil(TOP.usually * usually.length)
          const average = scores.length ? scores.reduce((a, c) => a + c, 0) / scores.length : 0
          const more = needed - scores.length
          const covered = more <= 0 || enough
          const item: Item = {
            id: `depth:${topic}`,
            title: topic,
            detail:
              `${scores.length} of ${usually.length}` +
              (scores.length ? ` · ${bandLabel(average)}` : ''),
            task: !scores.length
              ? `Drill ${needed} of its ${qs(usually.length)}`
              : covered
                ? `Bring its average near Nailed It (now ${bandLabel(average)})`
                : `Drill ${more} more`,
            to: setUrl(topic, 'usually', tierStart(usually, drills).number, home),
            numbers: usually.filter((x) => band(x) !== 'nailed').map((x) => x.number),
            done: covered && (average >= GOAL_AVERAGE || strong),
          }
          return { item, average }
        })
      if (!rows.length) return []
      // The category furthest from Nailed It is where to raise the average
      const weakest = rows.reduce((w, x) => (x.average < w.average ? x : w))
      return [
        ...rows.map((x) => x.item),
        {
          id: 'depth:average',
          title: 'Your average',
          detail: bandLabel(strength),
          task: `Bring your average near Nailed It${strength === null ? '' : ` (now ${bandLabel(strength)})`}`,
          to: weakest.item.to,
          numbers: weakest.item.numbers,
          done: strong,
        },
      ]
    }
    case 'mocks':
      return group('mock').map((m) => ({
        id: m.id,
        title: m.name,
        detail: m.detail,
        // Done once passed
        task:
          m.detail === 'Not yet'
            ? 'Take one and pass it'
            : m.detail.startsWith('Too short')
              ? `Retake it and answer at least ${PASS.min}`
              : `Retake it (best so far: ${m.detail.replace(/^Best /, '')})`,
        to: (m.mock && mockTo[m.mock]) ?? PAGE_PATH['mock-interviews'],
        numbers: [],
        done: m.done,
      }))
  }
}
